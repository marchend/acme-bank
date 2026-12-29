"""The data files hold together: every link resolves and nothing depends on today's date."""

from __future__ import annotations

import json
import unittest
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List

DATA_DIR = Path(__file__).resolve().parents[1] / "data"


def load(name: str) -> List[Dict[str, Any]]:
    return json.loads((DATA_DIR / name).read_text(encoding="utf-8"))


class DataTests(unittest.TestCase):
    def setUp(self) -> None:
        self.customers = load("customers.json")
        self.accounts = load("accounts.json")
        self.transactions = load("transactions.json")

    def test_there_are_exactly_two_customers_one_premier_one_retail(self) -> None:
        self.assertEqual(sorted(row["segment"] for row in self.customers), ["PREMIER", "RETAIL"])
        self.assertEqual(len({row["username"].lower() for row in self.customers}), 2)

    def test_the_premier_customer_has_three_accounts_and_the_retail_customer_four(self) -> None:
        by_segment = {row["segment"]: row["id"] for row in self.customers}
        counts = {
            segment: sum(1 for account in self.accounts if account["customerId"] == customer_id)
            for segment, customer_id in by_segment.items()
        }
        self.assertEqual(counts, {"PREMIER": 3, "RETAIL": 4})

    def test_ids_are_unique(self) -> None:
        for rows in (self.customers, self.accounts, self.transactions):
            ids = [row["id"] for row in rows]
            self.assertEqual(len(ids), len(set(ids)))

    def test_every_account_belongs_to_a_customer(self) -> None:
        customer_ids = {row["id"] for row in self.customers}
        for account in self.accounts:
            self.assertIn(account["customerId"], customer_ids, account["id"])

    def test_every_transaction_belongs_to_an_account(self) -> None:
        account_ids = {row["id"] for row in self.accounts}
        for transaction in self.transactions:
            self.assertIn(transaction["accountId"], account_ids, transaction["id"])

    def test_every_account_has_a_handful_of_transactions(self) -> None:
        for account in self.accounts:
            count = sum(1 for row in self.transactions if row["accountId"] == account["id"])
            self.assertGreaterEqual(count, 3, account["id"])

    def test_descriptions_are_unique_within_an_account(self) -> None:
        # A tester picks a row by what it says, so two rows must never say the same thing.
        for account in self.accounts:
            descriptions = [row["description"] for row in self.transactions if row["accountId"] == account["id"]]
            self.assertEqual(len(descriptions), len(set(descriptions)), account["id"])

    def test_money_is_whole_cents(self) -> None:
        for account in self.accounts:
            self.assertIsInstance(account["balanceCents"], int)
            self.assertIsInstance(account["availableCents"], int)
        for transaction in self.transactions:
            self.assertIsInstance(transaction["amountCents"], int)
            self.assertNotEqual(transaction["amountCents"], 0)

    def test_only_credit_accounts_differ_between_balance_and_available(self) -> None:
        for account in self.accounts:
            if account["type"] == "CREDIT":
                self.assertLess(account["balanceCents"], 0, account["id"])
                self.assertGreater(account["availableCents"], 0, account["id"])
            else:
                self.assertEqual(account["balanceCents"], account["availableCents"], account["id"])

    def test_dates_are_fixed_utc_timestamps(self) -> None:
        for transaction in self.transactions:
            parsed = datetime.strptime(transaction["postedAt"], "%Y-%m-%dT%H:%M:%SZ")
            self.assertEqual(parsed.year, 2026, transaction["id"])

    def test_text_is_plain_ascii(self) -> None:
        # Labels are matched character for character when the app is driven; keep them typeable.
        for rows in (self.customers, self.accounts, self.transactions):
            for row in rows:
                for value in row.values():
                    if isinstance(value, str):
                        self.assertTrue(value.isascii(), value)


if __name__ == "__main__":
    unittest.main()
