"""The mock backend, driven over real HTTP.

Written with ``unittest`` so it runs two ways with nothing installed:

    pytest                                             (repo root)
    python3 -m unittest discover -s mock-backend/tests

Each test class starts its own server on a free port, so runs never collide.
"""

from __future__ import annotations

import http.client
import json
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from typing import Any, Dict, Optional, Tuple

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

import server  # noqa: E402  (needs the path line above)

PREMIER = "PREMIER"
RETAIL = "RETAIL"


def credentials(segment: str) -> Tuple[str, str]:
    """The username and password of the one customer in ``segment``."""
    rows = json.loads((BACKEND_DIR / "data" / "customers.json").read_text(encoding="utf-8"))
    (row,) = [row for row in rows if row["segment"] == segment]
    return row["username"], row["password"]


class ApiTestCase(unittest.TestCase):
    """Starts one server for the class and resets it before every test."""

    bank: server.Bank
    httpd: Any
    port: int

    @classmethod
    def setUpClass(cls) -> None:
        cls.bank = server.Bank()
        cls.httpd = server.make_server("127.0.0.1", 0, bank=cls.bank, quiet=True)
        cls.port = cls.httpd.server_address[1]
        cls._thread = threading.Thread(target=cls.httpd.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True)
        cls._thread.start()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.httpd.shutdown()
        cls.httpd.server_close()
        cls._thread.join(timeout=5)

    def setUp(self) -> None:
        self.bank.reset()

    def call(
        self,
        method: str,
        path: str,
        body: Any = None,
        token: Optional[str] = None,
        raw: Optional[bytes] = None,
    ) -> Tuple[int, Dict[str, Any]]:
        headers: Dict[str, str] = {}
        payload = raw
        if body is not None:
            payload = json.dumps(body).encode("utf-8")
            headers["Content-Type"] = "application/json"
        if token is not None:
            headers["Authorization"] = "Bearer " + token
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        try:
            connection.request(method, path, body=payload, headers=headers)
            response = connection.getresponse()
            return response.status, json.loads(response.read().decode("utf-8"))
        finally:
            connection.close()

    def sign_in(self, segment: str) -> str:
        username, password = credentials(segment)
        status, body = self.call("POST", "/api/login", {"username": username, "password": password})
        self.assertEqual(status, 200, body)
        return body["token"]


class HealthTests(ApiTestCase):
    def test_health_answers_without_signing_in(self) -> None:
        self.assertEqual(self.call("GET", "/health"), (200, {"status": "ok"}))


class LoginTests(ApiTestCase):
    def test_premier_customer_signs_in(self) -> None:
        username, password = credentials(PREMIER)
        status, body = self.call("POST", "/api/login", {"username": username, "password": password})
        self.assertEqual(status, 200)
        self.assertTrue(body["token"])
        self.assertEqual(
            body["customer"],
            {"id": "cust-1001", "displayName": "Demo User", "segment": "PREMIER"},
        )

    def test_retail_customer_signs_in(self) -> None:
        username, password = credentials(RETAIL)
        status, body = self.call("POST", "/api/login", {"username": username, "password": password})
        self.assertEqual(status, 200)
        self.assertTrue(body["token"])
        self.assertEqual(
            body["customer"],
            {"id": "cust-1002", "displayName": "Bankuser One", "segment": "RETAIL"},
        )

    def test_each_sign_in_gets_its_own_token(self) -> None:
        self.assertNotEqual(self.sign_in(PREMIER), self.sign_in(PREMIER))

    def test_wrong_password_is_rejected(self) -> None:
        username, _ = credentials(PREMIER)
        _, other_customers_password = credentials(RETAIL)
        for wrong in ("not-the-password", "", other_customers_password):
            with self.subTest(password_length=len(wrong)):
                status, body = self.call("POST", "/api/login", {"username": username, "password": wrong})
                self.assertEqual(status, 401)
                self.assertEqual(body["code"], "INVALID_CREDENTIALS")
                self.assertNotIn("token", body)

    def test_unknown_username_is_rejected(self) -> None:
        _, password = credentials(PREMIER)
        status, body = self.call("POST", "/api/login", {"username": "nobody.here", "password": password})
        self.assertEqual(status, 401)
        self.assertEqual(body["code"], "INVALID_CREDENTIALS")

    def test_username_ignores_case_and_outer_spaces(self) -> None:
        username, password = credentials(PREMIER)
        status, _ = self.call(
            "POST", "/api/login", {"username": "  " + username.upper() + " ", "password": password}
        )
        self.assertEqual(status, 200)

    def test_a_missing_field_is_rejected(self) -> None:
        username, password = credentials(PREMIER)
        for body in ({"username": username}, {"password": password}, {}):
            with self.subTest(fields=sorted(body)):
                status, answer = self.call("POST", "/api/login", body)
                self.assertEqual(status, 401)
                self.assertEqual(answer["code"], "INVALID_CREDENTIALS")

    def test_a_body_that_is_not_a_json_object_is_a_bad_request(self) -> None:
        for raw in (b"not json", b"[1, 2]", b""):
            with self.subTest(raw=raw):
                status, body = self.call("POST", "/api/login", raw=raw)
                self.assertEqual(status, 400)
                self.assertEqual(body["code"], "BAD_REQUEST")

    def test_the_password_never_comes_back(self) -> None:
        username, password = credentials(PREMIER)
        _, body = self.call("POST", "/api/login", {"username": username, "password": password})
        self.assertNotIn(password, json.dumps(body))
        self.assertNotIn("password", body["customer"])
        self.assertNotIn("username", body["customer"])


class HomeTests(ApiTestCase):
    def test_home_needs_a_token(self) -> None:
        for token in (None, "", "not-a-real-token"):
            with self.subTest(token=token):
                status, body = self.call("GET", "/api/home", token=token)
                self.assertEqual(status, 401)
                self.assertEqual(body["code"], "UNAUTHORIZED")

    def test_premier_customer_sees_their_three_accounts(self) -> None:
        status, body = self.call("GET", "/api/home", token=self.sign_in(PREMIER))
        self.assertEqual(status, 200)
        self.assertEqual([row["id"] for row in body["accounts"]], ["acct-1", "acct-2", "acct-3"])
        self.assertEqual(body["totalBalanceCents"], 2261518)
        self.assertEqual(body["currency"], "USD")
        self.assertEqual(
            body["accounts"][0],
            {
                "id": "acct-1",
                "name": "Unlimited Chequing",
                "type": "CHEQUING",
                "last4": "4821",
                "balanceCents": 428752,
                "availableCents": 428752,
                "currency": "USD",
            },
        )

    def test_retail_customer_sees_their_four_accounts(self) -> None:
        status, body = self.call("GET", "/api/home", token=self.sign_in(RETAIL))
        self.assertEqual(status, 200)
        self.assertEqual(
            [row["id"] for row in body["accounts"]], ["acct-11", "acct-12", "acct-13", "acct-14"]
        )
        self.assertEqual(body["totalBalanceCents"], 3083033)

    def test_the_total_is_the_sum_of_the_balances_shown(self) -> None:
        for segment in (PREMIER, RETAIL):
            with self.subTest(segment=segment):
                _, body = self.call("GET", "/api/home", token=self.sign_in(segment))
                self.assertEqual(
                    body["totalBalanceCents"], sum(row["balanceCents"] for row in body["accounts"])
                )

    def test_each_customer_is_greeted_by_their_own_name(self) -> None:
        expected = {
            PREMIER: {"id": "cust-1001", "displayName": "Demo User", "segment": "PREMIER"},
            RETAIL: {"id": "cust-1002", "displayName": "Bankuser One", "segment": "RETAIL"},
        }
        for segment, customer in expected.items():
            with self.subTest(segment=segment):
                _, body = self.call("GET", "/api/home", token=self.sign_in(segment))
                self.assertEqual(body["customer"], customer)


class AccountTests(ApiTestCase):
    def test_an_account_needs_a_token(self) -> None:
        status, body = self.call("GET", "/api/accounts/acct-1")
        self.assertEqual(status, 401)
        self.assertEqual(body["code"], "UNAUTHORIZED")

    def test_own_account_comes_with_its_transactions_newest_first(self) -> None:
        status, body = self.call("GET", "/api/accounts/acct-1", token=self.sign_in(PREMIER))
        self.assertEqual(status, 200)
        self.assertEqual(body["name"], "Unlimited Chequing")
        self.assertEqual(body["balanceCents"], 428752)
        self.assertEqual([row["id"] for row in body["transactions"]], ["txn-9", "txn-8", "txn-6", "txn-3"])
        self.assertEqual(
            body["transactions"][0],
            {
                "id": "txn-9",
                "description": "Coffee Bar",
                "amountCents": -475,
                "postedAt": "2026-06-07T13:11:00Z",
                "category": "dining",
            },
        )

    def test_a_credit_card_owes_its_balance_and_has_credit_available(self) -> None:
        _, body = self.call("GET", "/api/accounts/acct-3", token=self.sign_in(PREMIER))
        self.assertEqual(body["type"], "CREDIT")
        self.assertEqual(body["balanceCents"], -61234)
        self.assertEqual(body["availableCents"], 938766)

    def test_another_customers_account_is_not_found(self) -> None:
        status, body = self.call("GET", "/api/accounts/acct-11", token=self.sign_in(PREMIER))
        self.assertEqual(status, 404)
        self.assertEqual(body["code"], "NOT_FOUND")
        status, _ = self.call("GET", "/api/accounts/acct-1", token=self.sign_in(RETAIL))
        self.assertEqual(status, 404)

    def test_an_unknown_account_is_not_found(self) -> None:
        status, body = self.call("GET", "/api/accounts/acct-999", token=self.sign_in(PREMIER))
        self.assertEqual(status, 404)
        self.assertEqual(body["code"], "NOT_FOUND")

    def test_another_customers_account_reads_exactly_like_one_that_does_not_exist(self) -> None:
        for segment, theirs in ((PREMIER, "acct-11"), (RETAIL, "acct-1")):
            with self.subTest(segment=segment):
                token = self.sign_in(segment)
                self.assertEqual(
                    self.call("GET", "/api/accounts/" + theirs, token=token),
                    self.call("GET", "/api/accounts/acct-999", token=token),
                )

    def test_every_account_on_home_opens(self) -> None:
        for segment in (PREMIER, RETAIL):
            token = self.sign_in(segment)
            _, home = self.call("GET", "/api/home", token=token)
            for summary in home["accounts"]:
                with self.subTest(account=summary["id"]):
                    status, detail = self.call("GET", "/api/accounts/" + summary["id"], token=token)
                    self.assertEqual(status, 200)
                    for field, value in summary.items():
                        self.assertEqual(detail[field], value)
                    self.assertGreaterEqual(len(detail["transactions"]), 3)


class TransactionTests(ApiTestCase):
    def test_a_transaction_needs_a_token(self) -> None:
        status, body = self.call("GET", "/api/transactions/txn-9")
        self.assertEqual(status, 401)
        self.assertEqual(body["code"], "UNAUTHORIZED")

    def test_own_transaction_shows_its_detail(self) -> None:
        status, body = self.call("GET", "/api/transactions/txn-7", token=self.sign_in(PREMIER))
        self.assertEqual(status, 200)
        self.assertEqual(
            body,
            {
                "id": "txn-7",
                "accountId": "acct-3",
                "accountName": "Platinum Credit Card",
                "description": "Grocery Mart",
                "amountCents": -8643,
                "currency": "USD",
                "postedAt": "2026-06-04T18:42:00Z",
                "category": "groceries",
                "status": "POSTED",
                "reference": "REF-000007",
            },
        )

    def test_another_customers_transaction_is_not_found(self) -> None:
        status, body = self.call("GET", "/api/transactions/txn-114", token=self.sign_in(PREMIER))
        self.assertEqual(status, 404)
        self.assertEqual(body["code"], "NOT_FOUND")

    def test_an_unknown_transaction_is_not_found(self) -> None:
        status, _ = self.call("GET", "/api/transactions/txn-999", token=self.sign_in(PREMIER))
        self.assertEqual(status, 404)

    def test_another_customers_transaction_reads_exactly_like_one_that_does_not_exist(self) -> None:
        for segment, theirs in ((PREMIER, "txn-114"), (RETAIL, "txn-9")):
            with self.subTest(segment=segment):
                token = self.sign_in(segment)
                status, body = self.call("GET", "/api/transactions/" + theirs, token=token)
                self.assertEqual(status, 404)
                self.assertEqual(
                    (status, body),
                    self.call("GET", "/api/transactions/txn-999", token=token),
                )

    def test_every_listed_transaction_opens_its_own_detail(self) -> None:
        for segment in (PREMIER, RETAIL):
            token = self.sign_in(segment)
            _, home = self.call("GET", "/api/home", token=token)
            for summary in home["accounts"]:
                _, account = self.call("GET", "/api/accounts/" + summary["id"], token=token)
                for row in account["transactions"]:
                    with self.subTest(transaction=row["id"]):
                        status, detail = self.call("GET", "/api/transactions/" + row["id"], token=token)
                        self.assertEqual(status, 200)
                        self.assertEqual(detail["accountId"], account["id"])
                        self.assertEqual(detail["accountName"], account["name"])
                        for field, value in row.items():
                            self.assertEqual(detail[field], value)


class ResetTests(ApiTestCase):
    def test_reset_signs_everyone_out(self) -> None:
        token = self.sign_in(PREMIER)
        self.assertEqual(self.call("GET", "/api/home", token=token)[0], 200)
        self.assertEqual(self.call("POST", "/__reset"), (200, {"status": "reset"}))
        self.assertEqual(self.call("GET", "/api/home", token=token)[0], 401)

    def test_sign_in_works_again_after_a_reset(self) -> None:
        self.call("POST", "/__reset")
        self.assertEqual(self.call("GET", "/api/home", token=self.sign_in(RETAIL))[0], 200)

    def test_reset_is_post_only(self) -> None:
        status, body = self.call("GET", "/__reset")
        self.assertEqual(status, 405)
        self.assertEqual(body["code"], "METHOD_NOT_ALLOWED")


class RoutingTests(ApiTestCase):
    def test_an_unknown_address_is_not_found(self) -> None:
        for path in ("/", "/nope", "/api/nope", "/api/accounts", "/api/accounts/acct-1/extra"):
            with self.subTest(path=path):
                status, body = self.call("GET", path, token=self.sign_in(PREMIER))
                self.assertEqual(status, 404)
                self.assertEqual(body["code"], "NOT_FOUND")

    def test_the_wrong_method_is_refused(self) -> None:
        token = self.sign_in(PREMIER)
        for method, path in (("GET", "/api/login"), ("POST", "/api/home"), ("DELETE", "/api/accounts/acct-1")):
            with self.subTest(method=method, path=path):
                status, body = self.call(method, path, token=token)
                self.assertEqual(status, 405)
                self.assertEqual(body["code"], "METHOD_NOT_ALLOWED")

    def test_a_trailing_slash_and_a_query_string_are_tolerated(self) -> None:
        self.assertEqual(self.call("GET", "/health/?probe=1")[0], 200)


class OwnDataTests(unittest.TestCase):
    """Cases that need data files of their own, so they build a bank from a copy."""

    def setUp(self) -> None:
        self.data_dir = Path(tempfile.mkdtemp(prefix="acme-bank-data-"))
        self.addCleanup(shutil.rmtree, self.data_dir, ignore_errors=True)
        for source in (BACKEND_DIR / "data").glob("*.json"):
            shutil.copy(source, self.data_dir / source.name)

    def serve(self, bank: server.Bank) -> int:
        httpd = server.make_server("127.0.0.1", 0, bank=bank, quiet=True)
        thread = threading.Thread(target=httpd.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True)
        thread.start()
        self.addCleanup(thread.join, 5)
        self.addCleanup(httpd.server_close)
        self.addCleanup(httpd.shutdown)
        return httpd.server_address[1]

    def test_transactions_are_sorted_newest_first_whatever_order_the_file_is_in(self) -> None:
        path = self.data_dir / "transactions.json"
        rows = json.loads(path.read_text(encoding="utf-8"))
        rows.sort(key=lambda row: row["postedAt"])  # oldest first: the opposite of what is served
        path.write_text(json.dumps(rows), encoding="utf-8")

        bank = server.Bank(data_dir=self.data_dir)
        session = bank.login(*credentials(PREMIER))
        assert session is not None
        account = bank.account(session["customer"]["id"], "acct-1")
        assert account is not None
        self.assertEqual([row["id"] for row in account["transactions"]], ["txn-9", "txn-8", "txn-6", "txn-3"])

    def test_a_reset_that_cannot_read_the_data_says_so_and_changes_nothing(self) -> None:
        bank = server.Bank(data_dir=self.data_dir)
        port = self.serve(bank)
        session = bank.login(*credentials(PREMIER))
        assert session is not None
        (self.data_dir / "accounts.json").write_text("not json", encoding="utf-8")

        connection = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
        try:
            connection.request("POST", "/__reset")
            response = connection.getresponse()
            self.assertEqual(response.status, 500)
            self.assertEqual(json.loads(response.read().decode("utf-8"))["code"], "INTERNAL_ERROR")
        finally:
            connection.close()
        self.assertEqual(bank.customer_id_for(session["token"]), session["customer"]["id"])


class BadRequestTests(ApiTestCase):
    def test_json_nested_too_deep_to_read_is_a_bad_request(self) -> None:
        raw = b"[" * 30000 + b"]" * 30000
        status, body = self.call("POST", "/api/login", raw=raw)
        self.assertEqual(status, 400)
        self.assertEqual(body["code"], "BAD_REQUEST")

    def test_a_body_shorter_than_it_claims_does_not_hold_the_server(self) -> None:
        self.httpd.RequestHandlerClass.timeout = 0.5
        self.addCleanup(setattr, self.httpd.RequestHandlerClass, "timeout", server.Handler.timeout)
        with socket.create_connection(("127.0.0.1", self.port), timeout=10) as stalled:
            stalled.sendall(
                b"POST /api/login HTTP/1.1\r\nHost: x\r\nContent-Type: application/json\r\n"
                b"Content-Length: 500\r\n\r\n{"
            )
            # The server gives up on the missing bytes, refuses the request and
            # closes the connection. It does not wait for ever.
            answer = b""
            while True:
                chunk = stalled.recv(4096)
                if not chunk:
                    break
                answer += chunk
        self.assertTrue(answer.startswith(b"HTTP/1.1 400 "), answer[:60])
        self.assertEqual(self.call("GET", "/health")[0], 200)


class CommandLineTests(unittest.TestCase):
    def test_the_script_starts_on_the_port_it_is_given(self) -> None:
        process = subprocess.Popen(
            [sys.executable, str(BACKEND_DIR / "server.py"), "--port", "0", "--quiet"],
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            assert process.stderr is not None
            banner = process.stderr.readline().strip()
            self.assertIn("listening on http://127.0.0.1:", banner)
            port = int(banner.rsplit(":", 1)[1])
            connection = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
            try:
                connection.request("GET", "/health")
                response = connection.getresponse()
                self.assertEqual(response.status, 200)
                self.assertEqual(json.loads(response.read().decode("utf-8")), {"status": "ok"})
            finally:
                connection.close()
        finally:
            process.terminate()
            process.wait(timeout=10)
            if process.stderr is not None:
                process.stderr.close()

    def test_a_port_already_in_use_is_explained_not_a_traceback(self) -> None:
        with socket.socket() as taken:
            taken.bind(("127.0.0.1", 0))
            taken.listen(1)
            result = subprocess.run(
                [sys.executable, str(BACKEND_DIR / "server.py"), "--port", str(taken.getsockname()[1])],
                capture_output=True,
                text=True,
                timeout=30,
            )
        self.assertEqual(result.returncode, 1)
        self.assertIn("cannot listen on 127.0.0.1", result.stderr)
        self.assertNotIn("Traceback", result.stderr)


if __name__ == "__main__":
    unittest.main()
