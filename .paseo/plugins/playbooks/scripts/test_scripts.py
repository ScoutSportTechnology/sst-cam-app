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
    def run_wait(self, paths, runs, base="development", head="abc", merge="merge-sha", runs_sha="abc"):
        with tempfile.TemporaryDirectory() as temp:
            gh = Path(temp, "gh")
            gh.write_text("#!/usr/bin/env bash\ncase \"$1 $2\" in\n"
                          "'pr view') if [[ \"$*\" == *potentialMergeCommit* ]]; then echo \"$MERGE_SHA\"; else echo \"$HEAD_SHA\"; fi;;\n"
                          "'pr diff') echo \"$DIFF_PATHS\";;\n"
                          "'run list') if [[ \" $* \" == *\" --commit $RUNS_SHA \"* ]]; then echo \"$RUNS\"; else echo '[]'; fi;;\nesac\n")
            gh.chmod(0o755)
            env = dict(os.environ, PATH=f"{temp}:{os.environ['PATH']}",
                       PLAYBOOK_INPUT_PR_URL="https://example.test/pull/1",
                       PLAYBOOK_INPUT_SHA="abc", PLAYBOOK_INPUT_BASE=base,
                       DIFF_PATHS=paths, RUNS=json.dumps(runs),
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
        self.assertNotEqual(result.returncode, 0)


class ChecksTests(unittest.TestCase):
    def run_checks(self, area, base="development", paths="lib/main.dart", just_rc=0, pin_rc=0, generated_changed=False):
        with tempfile.TemporaryDirectory() as temp:
            for name, content in {
                "git": "#!/usr/bin/env bash\ncase \"$1\" in fetch) echo fetch:$4 >&2;; diff) echo diff:$3 >&2; echo \"${DIFF_PATHS}\";; esac\n",
                "just": "#!/usr/bin/env bash\necho just:$* BASE:${BASE:-unset} CI:${CI:-unset}; exit \"${JUST_RC:-0}\"\n",
                "timeout": "#!/usr/bin/env bash\necho timeout:$1; shift; \"$@\"\n",
            }.items():
                tool = Path(temp, name)
                tool.write_text(content)
                tool.chmod(0o755)
            fake_diff = Path(temp, "diff")
            fake_diff.write_text('#!/usr/bin/env bash\nif [ "$GENERATED_CHANGED" = 1 ]; then echo generated bindings changed; exit 1; fi\n')
            fake_diff.chmod(0o755)
            pin = Path(temp, "scripts/ci/check-proto-pin.sh")
            pin.parent.mkdir(parents=True)
            pin.write_text('#!/usr/bin/env bash\necho pin:$1; exit "${PIN_RC:-0}"\n')
            pin.chmod(0o755)
            env = dict(os.environ, PATH=f"{temp}:{os.environ['PATH']}",
                       PLAYBOOK_INPUT_AREA=area, PLAYBOOK_INPUT_BASE=base,
                       DIFF_PATHS=paths, JUST_RC=str(just_rc), PIN_RC=str(pin_rc),
                       GENERATED_CHANGED="1" if generated_changed else "0")
            return subprocess.run([SCRIPTS / "checks.sh"], cwd=temp, env=env,
                                  capture_output=True, text=True, check=False)

    def test_checks_fetches_base_tip_and_uses_it_in_diff(self):
        result = self.run_checks("app", base="release/1.2.3")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("fetch:refs/heads/release/1.2.3:refs/remotes/origin/release/1.2.3", result.stderr)
        self.assertIn("diff:origin/release/1.2.3...HEAD", result.stderr)
        self.assertIn("CI:true", result.stdout)

    def test_app_runs_full_ci_in_container_with_timeout(self):
        result = self.run_checks("app")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("timeout:3600\njust:ci BASE:development", result.stdout)
        self.assertNotIn("pin:", result.stdout)

    def test_all_runs_full_ci(self):
        result = self.run_checks("all", paths="scripts/ci/tool.sh")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("just:ci BASE:development", result.stdout)

    def test_proto_checks_pin_and_generated_diff_without_ci(self):
        result = self.run_checks("proto", base="release/1.2.3", paths="proto/foo.proto")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("pin:release/1.2.3", result.stdout)
        self.assertIn("just:gen-proto", result.stdout)
        self.assertNotIn("just:ci", result.stdout)

    def test_proto_rejects_generated_bindings_changed(self):
        result = self.run_checks("proto", paths="proto/foo.proto", generated_changed=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("generated bindings changed", result.stdout)

    def test_proto_rejects_bad_pin(self):
        result = self.run_checks("proto", paths="proto/foo.proto", pin_rc=9)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("just:gen-proto", result.stdout)

    def test_docs_run_lint_without_build_for_docs_diff(self):
        result = self.run_checks("docs", paths="docs/readme.md")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("just:lint BASE:development", result.stdout)
        self.assertNotIn("just:ci", result.stdout)
        self.assertNotIn("just:compile", result.stdout)
        self.assertNotIn("pin:", result.stdout)

    def test_docs_lint_failure_propagates(self):
        result = self.run_checks("docs", paths="docs/readme.md", just_rc=7)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("lint passed", result.stdout)

    def test_docs_reject_playbook_script_change(self):
        result = self.run_checks("docs", paths=".paseo/plugins/playbooks/scripts/run-hil.sh")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("just:", result.stdout)

    def test_docs_reject_ci_triggering_path(self):
        result = self.run_checks("docs", paths="lib/main.dart")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("just:", result.stdout)

    def test_all_runs_ci_even_for_docs_only_diff(self):
        result = self.run_checks("all", paths="docs/readme.md")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("just:ci", result.stdout)

    def test_unknown_area_rejected_before_git_or_build(self):
        result = self.run_checks("skip-everything")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("fetch:", result.stdout)
        self.assertNotIn("just:", result.stdout)

    def test_unknown_base_rejected_before_git_or_build(self):
        result = self.run_checks("app", base="feat/unsafe")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("fetch:", result.stdout)
        self.assertNotIn("just:", result.stdout)

    def test_main_is_valid_base(self):
        result = self.run_checks("docs", base="main", paths="README.md")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_ci_failure_propagates(self):
        result = self.run_checks("app", just_rc=17)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("Checks passed", result.stdout)


if __name__ == "__main__":
    unittest.main()
