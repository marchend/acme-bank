#!/usr/bin/env python3
"""Acme Bank mock backend.

Python standard library only: nothing to install, so it starts anywhere
``python3`` exists (3.9 or newer).

    python3 mock-backend/server.py --port 8787

Endpoints
    POST /api/login              {"username", "password"} -> {"token", "customer"}
    GET  /api/home               the signed-in customer, their total and accounts
    GET  /api/accounts/<id>      one account and its transactions, newest first
    GET  /api/transactions/<id>  one transaction
    GET  /health                 liveness, no sign-in needed
    POST /__reset                test-only: sign everyone out, re-read the data files

Every ``/api`` route except login needs ``Authorization: Bearer <token>``.
A missing or unknown token is 401. An account or transaction that belongs to
another customer is 404, the same answer as one that does not exist, so the
API never confirms what another customer holds.

Money is whole cents (``balanceCents``, ``amountCents``) so no client has to
round a float. Dates are fixed ISO-8601 UTC strings in the data files, which
keeps every run repeatable.
"""

from __future__ import annotations

import argparse
import hmac
import json
import secrets
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Tuple

DATA_DIR = Path(__file__).resolve().parent / "data"
DEFAULT_PORT = 8787
MAX_BODY_BYTES = 64 * 1024


class Bank:
    """The bank's data and the sessions that are signed in right now.

    Sessions live in memory only: restarting the server, or ``reset()``,
    signs everyone out.
    """

    def __init__(self, data_dir: Path = DATA_DIR) -> None:
        self._data_dir = Path(data_dir)
        self._lock = threading.Lock()
        self._customers: Dict[str, Dict[str, Any]] = {}
        self._accounts: Dict[str, Dict[str, Any]] = {}
        self._transactions: Dict[str, Dict[str, Any]] = {}
        self._sessions: Dict[str, str] = {}
        self.reset()

    # -- data ---------------------------------------------------------------

    def _read(self, name: str) -> List[Dict[str, Any]]:
        with open(self._data_dir / name, encoding="utf-8") as handle:
            return json.load(handle)

    def reset(self) -> None:
        """Sign everyone out and load the data files again."""
        customers = {row["id"]: row for row in self._read("customers.json")}
        accounts = {row["id"]: row for row in self._read("accounts.json")}
        transactions = {row["id"]: row for row in self._read("transactions.json")}
        with self._lock:
            self._customers = customers
            self._accounts = accounts
            self._transactions = transactions
            self._sessions = {}

    # -- sign-in ------------------------------------------------------------

    def login(self, username: Any, password: Any) -> Optional[Dict[str, Any]]:
        """Return ``{"token", "customer"}``, or ``None`` when the pair is wrong."""
        if not isinstance(username, str) or not isinstance(password, str):
            return None
        wanted = username.strip().lower()
        with self._lock:
            customer = next(
                (row for row in self._customers.values() if row["username"].lower() == wanted),
                None,
            )
            if customer is None:
                return None
            if not hmac.compare_digest(password.encode("utf-8"), customer["password"].encode("utf-8")):
                return None
            token = secrets.token_hex(16)
            self._sessions[token] = customer["id"]
            return {"token": token, "customer": _public_customer(customer)}

    def customer_id_for(self, token: Optional[str]) -> Optional[str]:
        if not token:
            return None
        with self._lock:
            return self._sessions.get(token)

    # -- reads --------------------------------------------------------------

    def home(self, customer_id: str) -> Dict[str, Any]:
        with self._lock:
            customer = self._customers[customer_id]
            accounts = [row for row in self._accounts.values() if row["customerId"] == customer_id]
        return {
            "customer": _public_customer(customer),
            "totalBalanceCents": sum(row["balanceCents"] for row in accounts),
            "currency": "USD",
            "accounts": [_public_account(row) for row in accounts],
        }

    def account(self, customer_id: str, account_id: str) -> Optional[Dict[str, Any]]:
        with self._lock:
            account = self._accounts.get(account_id)
            if account is None or account["customerId"] != customer_id:
                return None
            transactions = [row for row in self._transactions.values() if row["accountId"] == account_id]
        transactions.sort(key=lambda row: row["postedAt"], reverse=True)
        body = _public_account(account)
        body["transactions"] = [
            {
                "id": row["id"],
                "description": row["description"],
                "amountCents": row["amountCents"],
                "postedAt": row["postedAt"],
                "category": row["category"],
            }
            for row in transactions
        ]
        return body

    def transaction(self, customer_id: str, transaction_id: str) -> Optional[Dict[str, Any]]:
        with self._lock:
            transaction = self._transactions.get(transaction_id)
            if transaction is None:
                return None
            account = self._accounts.get(transaction["accountId"])
            if account is None or account["customerId"] != customer_id:
                return None
        return {
            "id": transaction["id"],
            "accountId": account["id"],
            "accountName": account["name"],
            "description": transaction["description"],
            "amountCents": transaction["amountCents"],
            "currency": account["currency"],
            "postedAt": transaction["postedAt"],
            "category": transaction["category"],
            "status": transaction["status"],
            "reference": transaction["reference"],
        }


def _public_customer(customer: Dict[str, Any]) -> Dict[str, Any]:
    """A customer as the API shows them: never the username or the password."""
    return {
        "id": customer["id"],
        "displayName": customer["displayName"],
        "segment": customer["segment"],
    }


def _public_account(account: Dict[str, Any]) -> Dict[str, Any]:
    return {
        "id": account["id"],
        "name": account["name"],
        "type": account["type"],
        "last4": account["last4"],
        "balanceCents": account["balanceCents"],
        "availableCents": account["availableCents"],
        "currency": account["currency"],
    }


Response = Tuple[int, Dict[str, Any]]


def _error(status: int, code: str, message: str) -> Response:
    return status, {"message": message, "code": code}


class Handler(BaseHTTPRequestHandler):
    """Routes one request. ``bank`` and ``quiet`` are set by ``make_server``."""

    bank: Bank
    quiet = False
    server_version = "AcmeBankMock/1.0"
    protocol_version = "HTTP/1.1"
    # Seconds to wait for the rest of a request. Without it a client that
    # promises more body than it sends holds its connection open for ever.
    timeout = 30

    # -- plumbing -----------------------------------------------------------

    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002 (stdlib signature)
        if not self.quiet:
            sys.stderr.write("mock-backend: %s\n" % (format % args))

    def _send(self, status: int, body: Dict[str, Any]) -> None:
        payload = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(payload)

    def _read_json(self) -> Optional[Dict[str, Any]]:
        """The request body as a JSON object, or ``None`` if it is not one."""
        try:
            length = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            return None
        if length > MAX_BODY_BYTES:
            self.close_connection = True  # the unread body would poison keep-alive
            return None
        if length <= 0:
            return None
        try:
            raw = self.rfile.read(length)
        except OSError:  # the rest of the body never came
            self.close_connection = True
            return None
        try:
            body = json.loads(raw.decode("utf-8"))
        except (ValueError, UnicodeDecodeError, RecursionError):
            # RecursionError: JSON nested too deep to parse is still not a body we take.
            return None
        return body if isinstance(body, dict) else None

    def _drain_body(self) -> None:
        """Read and discard a body we do not use, so keep-alive stays in step."""
        try:
            length = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            length = 0
        if length > MAX_BODY_BYTES:
            self.close_connection = True
        elif length > 0:
            try:
                self.rfile.read(length)
            except OSError:  # the rest of the body never came
                self.close_connection = True

    def _customer_id(self) -> Optional[str]:
        header = self.headers.get("Authorization") or ""
        scheme, _, token = header.partition(" ")
        if scheme.lower() != "bearer":
            return None
        return self.bank.customer_id_for(token.strip())

    def _path(self) -> str:
        path = self.path.split("?", 1)[0].split("#", 1)[0]
        return path.rstrip("/") or "/"

    # -- routes -------------------------------------------------------------

    def _answer(self, route: Callable[[str], Response]) -> None:
        """Send what ``route`` returns. If it raises, say so instead of dropping the connection."""
        try:
            status, body = route(self._path())
        except Exception as error:  # noqa: BLE001 (a mock that answers is easier to debug)
            self.log_message("error: %r", error)
            self.close_connection = True  # an unread body would poison keep-alive
            status, body = _error(500, "INTERNAL_ERROR", "The mock backend could not answer.")
        self._send(status, body)

    def do_GET(self) -> None:  # noqa: N802 (stdlib name)
        self._answer(self._route_get)

    def do_POST(self) -> None:  # noqa: N802 (stdlib name)
        self._answer(self._route_post)

    def _other_method(self) -> None:
        self._drain_body()
        self._send(*_error(405, "METHOD_NOT_ALLOWED", "This API answers GET and POST only."))

    do_PUT = do_PATCH = do_DELETE = _other_method  # noqa: N815 (stdlib names)

    def _route_get(self, path: str) -> Response:
        if path == "/health":
            return 200, {"status": "ok"}
        if path in ("/api/login", "/__reset"):
            return _error(405, "METHOD_NOT_ALLOWED", "Use POST for this address.")
        if not path.startswith("/api/"):
            return _error(404, "NOT_FOUND", "Nothing is served at this address.")

        customer_id = self._customer_id()
        if customer_id is None:
            return _error(401, "UNAUTHORIZED", "Sign in to continue.")

        if path == "/api/home":
            return 200, self.bank.home(customer_id)

        parts = path.split("/")  # ["", "api", "<collection>", "<id>"]
        if len(parts) == 4 and parts[3]:
            if parts[2] == "accounts":
                account = self.bank.account(customer_id, parts[3])
                if account is not None:
                    return 200, account
                return _error(404, "NOT_FOUND", "Account not found.")
            if parts[2] == "transactions":
                transaction = self.bank.transaction(customer_id, parts[3])
                if transaction is not None:
                    return 200, transaction
                return _error(404, "NOT_FOUND", "Transaction not found.")
        return _error(404, "NOT_FOUND", "Nothing is served at this address.")

    def _route_post(self, path: str) -> Response:
        if path == "/api/login":
            body = self._read_json()
            if body is None:
                return _error(400, "BAD_REQUEST", "Send a JSON object with username and password.")
            session = self.bank.login(body.get("username"), body.get("password"))
            if session is None:
                return _error(401, "INVALID_CREDENTIALS", "Invalid username or password.")
            return 200, session
        self._drain_body()
        if path == "/__reset":
            self.bank.reset()
            return 200, {"status": "reset"}
        if path == "/health" or path.startswith("/api/"):
            return _error(405, "METHOD_NOT_ALLOWED", "Use GET for this address.")
        return _error(404, "NOT_FOUND", "Nothing is served at this address.")


def make_server(
    host: str = "127.0.0.1",
    port: int = DEFAULT_PORT,
    bank: Optional[Bank] = None,
    quiet: bool = False,
) -> ThreadingHTTPServer:
    """Build a server that is ready for ``serve_forever()``. Port 0 picks a free one."""
    handler = type("BoundHandler", (Handler,), {"bank": bank or Bank(), "quiet": quiet})
    server = ThreadingHTTPServer((host, port), handler)
    server.daemon_threads = True
    return server


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Acme Bank mock backend")
    parser.add_argument("--host", default="127.0.0.1", help="address to listen on (default 127.0.0.1)")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="port to listen on (default %d)" % DEFAULT_PORT)
    parser.add_argument("--quiet", action="store_true", help="do not log each request")
    args = parser.parse_args(argv)

    try:
        server = make_server(args.host, args.port, quiet=args.quiet)
    except OSError as error:
        sys.stderr.write(
            "mock-backend: cannot listen on %s:%d (%s). Is another copy already running? "
            "Pick another port with --port.\n" % (args.host, args.port, error.strerror or error)
        )
        return 1
    host, port = server.server_address[:2]
    sys.stderr.write("mock-backend: listening on http://%s:%d\n" % (host, port))
    sys.stderr.flush()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
