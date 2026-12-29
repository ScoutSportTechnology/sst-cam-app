#!/usr/bin/env python3
"""Offline behavior checks for the playbook check step."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import json

SCRIPTS = Path(__file__).parent


class PrTests(unittest.TestCase):
    def run_wait(self, paths, runs, base="development", head="abc", merge="merge-sha", runs_sha="abc", older=""):
        with tempfile.TemporaryDirectory() as temp:
            gh = Path(temp, "gh")
            gh.write_text("#!/usr/bin/env bash\ncase \"$1 $2\" in\n"
                          "'pr view') if [[ \"$*\" == *potentialMergeCommit* ]]; then echo \"$MERGE_SHA\"; else echo \"$HEAD_SHA\"; fi;;\n"
                          "'pr diff') echo \"$DIFF_PATHS\";;\n"
                          "'run list') if [[ \" $* \" == *\" --commit $RUNS_SHA \"* ]]; then echo \"$RUNS\"; else echo '[]'; fi;;\nesac\n")
            gh.chmod(0o755)
            # Only the commit in $OLDER_SHA is an ancestor of the PR's sha.
            git = Path(temp, "git")
            git.write_text("#!/usr/bin/env bash\n"
                           "[ \"$*\" = \"merge-base --is-ancestor $OLDER_SHA abc\" ]\n")
            git.chmod(0o755)
            env = dict(os.environ, PATH=f"{temp}:{os.environ['PATH']}",
                       PLAYBOOK_INPUT_PR_URL="https://example.test/pull/1",
                       PLAYBOOK_INPUT_SHA="abc", PLAYBOOK_INPUT_BASE=base,
                       OLDER_SHA=older, DIFF_PATHS=paths, RUNS=json.dumps(runs),
                       HEAD_SHA=head, MERGE_SHA=merge, RUNS_SHA=runs_sha)
            return subprocess.run([SCRIPTS / "wait-ci.sh"], cwd=temp, env=env,
                                  capture_output=True, text=True, check=False)

    def test_docs_only_waits_for_lint_workflow(self):
        result = self.run_wait("docs/readme.md", [])
        self.assertEqual(result.returncode, 75, result.stdout + result.stderr)

    def test_docs_only_waits_for_lint_job_success(self):
        runs = [{"workflowName": "ci", "status": "completed", "conclusion": "success",
                 "databaseId": 1, "createdAt": "2026-01-01T00:00:00Z"}]
        result = self.run_wait("docs/readme.md", runs)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_finds_pull_request_run_by_head_sha(self):
        # GitHub files pull_request runs under the PR head commit, not the merge commit.
        runs = [{"workflowName": "ci", "status": "completed", "conclusion": "success",
                 "databaseId": 1, "createdAt": "2026-01-01T00:00:00Z"}]
        result = self.run_wait("lib/main.dart", runs, runs_sha="abc", merge="merge-sha")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_code_pr_waits_for_ci(self):
        result = self.run_wait("lib/main.dart", [])
        self.assertEqual(result.returncode, 75, result.stdout + result.stderr)

    def test_rejects_retargeted_pr_base(self):
        result = self.run_merge(base="development", actual_base="main")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("MERGED", result.stdout)

    def run_merge(self, base="development", actual_base="development", head="abc", checks="success"):
        with tempfile.TemporaryDirectory() as temp:
            gh = Path(temp, "gh")
            gh.write_text("#!/usr/bin/env bash\ncase \"$1 $2\" in\n"
                          "'pr view') if [[ \"$*\" == *baseRefName* ]]; then echo \"$ACTUAL_BASE\"; else echo \"$HEAD_SHA\"; fi;;\n"
                          "'pr checks') if [ \"$CHECK_STATE\" = success ]; then echo true; else echo false; fi;;\n"
                          "'pr merge') echo MERGED;;\nesac\n")
            gh.chmod(0o755)
            env = dict(os.environ, PATH=f"{temp}:{os.environ['PATH']}",
                       PLAYBOOK_INPUT_PR_URL="https://example.test/pull/1",
                       PLAYBOOK_INPUT_SHA="abc", PLAYBOOK_INPUT_BASE=base,
                       HEAD_SHA=head, ACTUAL_BASE=actual_base, CHECK_STATE=checks)
            return subprocess.run([SCRIPTS / "merge-pr.sh"], cwd=temp, env=env,
                                  capture_output=True, text=True, check=False)

    def test_rejects_failing_checks_before_merge(self):
        result = self.run_merge(checks="failure")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("MERGED", result.stdout)

    def test_merges_same_head_base_and_green_checks(self):
        result = self.run_merge()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("MERGED", result.stdout)

    def test_rejects_changed_head_even_for_docs(self):
        result = self.run_wait("docs/readme.md", [], head="other")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("PR head changed", result.stdout)

    def test_waits_while_github_still_shows_the_previous_head(self):
        # Right after a push GitHub can return the old head for a moment.
        result = self.run_wait("lib/main.dart", [], head="old", older="old")
        self.assertEqual(result.returncode, 75, result.stdout + result.stderr)

    def test_waits_when_github_does_not_answer(self):
        result = self.run_wait("lib/main.dart", [], head="")
        self.assertEqual(result.returncode, 75, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
