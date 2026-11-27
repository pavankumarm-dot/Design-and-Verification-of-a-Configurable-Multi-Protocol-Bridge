"""Exercise the production-instance parser with an archived native report."""
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

from check_unified_coverage import instance_counts, instance_sections, read_production, validate_counts


ROOT = Path(__file__).resolve().parents[1]
REPORT = Path(sys.argv.pop(1))


class CountsTests(unittest.TestCase):
    def test_covered_exceeds_total(self):
        with self.assertRaisesRegex(ValueError, "Inconsistent coverage counts"):
            validate_counts(285, 4294966994, 587, 70.5263)

    def test_invalid_percent(self):
        with self.assertRaisesRegex(ValueError, "percentage"):
            validate_counts(4, 3, 1, 100)

    def test_duplicate_section(self):
        html = "<div id='instance1_linecov'>Statement Coverage of Instance 1 : tb.dut </button>"
        with self.assertRaisesRegex(ValueError, "Duplicate coverage section"):
            instance_sections(html + html)

    def test_malformed_counts(self):
        with self.assertRaisesRegex(ValueError, "Missing branch coverage table"):
            instance_counts("malformed", "branch")


class NativeReportTests(unittest.TestCase):
    def setUp(self):
        self.work = tempfile.TemporaryDirectory(dir=ROOT / "build/stage4c")
        self.addCleanup(self.work.cleanup)
        self.report = Path(self.work.name)
        for pattern in ("dashboard.*", "mod*.html", "modinfo.txt"):
            for file in REPORT.glob(pattern):
                shutil.copyfile(file, self.report / file.name)

    def read(self):
        return list(read_production(self.report, ROOT))

    def replace_modules(self, old, new):
        modules = self.report / "modules.html"
        text = modules.read_text(encoding="utf-8")
        self.assertIn(old, text)
        modules.write_text(text.replace(old, new), encoding="utf-8")

    def test_positive(self):
        self.assertEqual(len(self.read()), 44)

    def test_missing_report(self):
        (self.report / "dashboard.txt").unlink()
        with self.assertRaises(FileNotFoundError):
            self.read()

    def test_empty_report(self):
        (self.report / "dashboard.txt").write_text("")
        with self.assertRaisesRegex(ValueError, "Empty report"):
            self.read()

    def test_malformed_dashboard(self):
        (self.report / "dashboard.txt").write_text("not a native dashboard")
        with self.assertRaisesRegex(ValueError, "Malformed native dashboard"):
            self.read()

    def test_missing_module(self):
        self.replace_modules("/rtl/uart_tx.sv", "/rtl/absent.sv")
        with self.assertRaisesRegex(ValueError, "Missing production modules"):
            self.read()

    def test_reference_inclusion(self):
        self.replace_modules("tb_bridge_integrated.dut.u_is", "tb_bridge_integrated.reference")
        with self.assertRaisesRegex(ValueError, "Unexpected or duplicate production instance"):
            self.read()

    def test_merge_copy(self):
        self.replace_modules("tb_bridge_integrated.dut.u_is", "tb_bridge_integrated.dut.u_is_mcopy1")
        with self.assertRaisesRegex(ValueError, "Unexpected native copy"):
            self.read()


if __name__ == "__main__":
    unittest.main(testRunner=unittest.TextTestRunner(stream=sys.stdout, verbosity=2))
