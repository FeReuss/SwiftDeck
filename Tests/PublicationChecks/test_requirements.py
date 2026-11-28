import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


class RequirementsChecks(unittest.TestCase):
    def test_requirements_pin_the_runtime_lock_wheels(self):
        """requirements.txt names every wheel of runtime.lock at its locked version, and nothing else."""
        lock = json.loads((ROOT / 'runtime.lock').read_text())
        locked = {wheel['name'].lower(): wheel['version'] for wheel in lock['wheels']}
        pinned = {}
        for line in (ROOT / 'requirements.txt').read_text().splitlines():
            line = line.split('#', 1)[0].strip()
            if not line:
                continue
            match = re.fullmatch(r'([A-Za-z0-9_.-]+)==([A-Za-z0-9_.+-]+)', line)
            self.assertIsNotNone(match, f'not an exact pin: {line}')
            pinned[match.group(1).lower()] = match.group(2)
        self.assertEqual(pinned, locked)


if __name__ == '__main__':
    unittest.main()
