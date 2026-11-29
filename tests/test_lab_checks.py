import copy
import unittest
from scripts.lab_checks import check_networks, compare_snapshots


class NetworkTests(unittest.TestCase):
    def test_rejects_vmware_subnet_inside_azure_range(self):
        with self.assertRaisesRegex(ValueError, "overlap"):
            check_networks([("hub", "10.60.0.0/16"), ("vmware", "10.60.8.0/24")])

    def test_rejects_noncanonical_network_and_ipv6(self):
        for value in ("192.168.1.1/24", "fd00::/64"):
            with self.assertRaises(ValueError):
                check_networks([("local", value)])

    def test_accepts_separate_networks(self):
        self.assertEqual(len(check_networks([("hub", "10.60.0.0/16"), ("vmware", "192.168.80.0/24")])), 2)


class DataTests(unittest.TestCase):
    def setUp(self):
        self.source = {"schema_version": 1,
                       "customers": [{"CustomerId": 1, "Name": "Synthetic"}],
                       "orders": [{"OrderId": 1, "Amount": "20.00"}, {"OrderId": 2, "Amount": "30.00"}],
                       "invoices": []}

    def test_row_reordering_does_not_change_data(self):
        target = copy.deepcopy(self.source)
        target["orders"].reverse()
        self.assertEqual(compare_snapshots(self.source, target)["result"], "match")

    def test_detects_corruption_even_when_counts_and_total_match(self):
        target = copy.deepcopy(self.source)
        target["orders"][0]["Amount"] = "25.00"
        target["orders"][1]["Amount"] = "25.00"
        with self.assertRaisesRegex(ValueError, "differ"):
            compare_snapshots(self.source, target)

    def test_rejects_deleted_row(self):
        target = copy.deepcopy(self.source)
        target["orders"].pop()
        with self.assertRaises(ValueError):
            compare_snapshots(self.source, target)

    def test_rejects_duplicate_primary_key(self):
        target = copy.deepcopy(self.source)
        target["orders"].append(target["orders"][0])
        with self.assertRaisesRegex(ValueError, "duplicate"):
            compare_snapshots(target, target)

    def test_rejects_truncated_snapshot(self):
        target = copy.deepcopy(self.source)
        del target["invoices"]
        with self.assertRaises(ValueError):
            compare_snapshots(self.source, target)


if __name__ == "__main__":
    unittest.main()
