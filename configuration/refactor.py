#!/usr/bin/env python3
"""
Wintersys Agile Deployment Toolkit (ADT) - Pure POSIX Refactoring Tool
Refactors strictly *.sh files across all ADT repositories.
"""

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

SKIP_BINARIES = {"sh", "bash", "dash", "true", "false", "test", "[", "env"}

FILE_TEST_PREFIX_RE = re.compile(
    r'(?:\[\s+!?\s*-[efrwxdsL]\s+|test\s+!?\s*-[efrwxdsL]\s+|which\s+|command\s+-v\s+)$'
)

BINARY_PATH_RE = re.compile(r'(?<![A-Za-z0-9_./-])(/(?:usr/)?(?:s?bin)/([A-Za-z0-9._+-]+))')


def is_target_sh_file(path: Path) -> bool:
    return path.is_file() and path.name.endswith(".sh")


def sanitize_var_name(bin_name: str) -> str:
    cleaned = re.sub(r'[^A-Za-z0-9]', '_', bin_name).upper()
    if cleaned and cleaned[0].isdigit():
        cleaned = "BIN_" + cleaned
    return cleaned


def convert_backticks_to_posix(text: str) -> str:
    out = []
    i = 0
    n = len(text)
    in_single_quote = False
    in_double_quote = False

    while i < n:
        ch = text[i]
        if ch == '\\' and not in_single_quote and i + 1 < n:
            out.append(ch + text[i + 1])
            i += 2
            continue
        if ch == "'" and not in_double_quote:
            in_single_quote = not in_single_quote
            out.append(ch)
            i += 1
            continue
        if ch == '"' and not in_single_quote:
            in_double_quote = not in_double_quote
            out.append(ch)
            i += 1
            continue
        if ch == '`' and not in_single_quote:
            j = i + 1
            inner = []
            found_close = False
            while j < n:
                if text[j] == '\\' and j + 1 < n:
                    if text[j + 1] == '`':
                        inner.append('`')
                        j += 2
                        continue
                    elif text[j + 1] in ('\\', '$'):
                        inner.append(text[j + 1])
                        j += 2
                        continue
                if text[j] == '`':
                    found_close = True
                    break
                inner.append(text[j])
                j += 1
            if found_close:
                converted_inner = convert_backticks_to_posix("".join(inner))
                out.append(f"$({converted_inner})")
                i = j + 1
                continue
        out.append(ch)
        i += 1
    return "".join(out)
def modernize_control_structures_and_expr(line: str) -> str:
    if line.lstrip().startswith("#"):
        return line

    line = re.sub(
        r'^(\s*(?:el)?if|\s*while)\s*\(\s*(.+?)\s*\)\s*(;?\s*(?:then|do)?\s*)$',
        r'\1 \2\3',
        line,
    )

    line = re.sub(
        r'\$\(\s*(?:/usr/bin/)?expr\s+\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?\s*([+\-*/%])\s*([0-9]+|\$\{?[A-Za-z_][A-Za-z0-9_]*\}?)\s*\)',
        lambda m: f"$(({m.group(1)} {m.group(2)} {m.group(3).strip('${}')}))",
        line,
    )
    return line


def extract_header_metadata(lines: list[str], filename: str) -> tuple[list[str], list[str], int]:
    purpose_lines = []
    usage_lines = []
    body_start = 0

    for idx, line in enumerate(lines):
        s = line.strip()
        if idx == 0 and s.startswith("#!"):
            body_start = idx + 1
            continue
        if s == "" or s.startswith("#"):
            body_start = idx + 1
            m_purpose = re.match(r'^#[:\s]*(?:Purpose|Description):\s*(.+)$', s, re.IGNORECASE)
            if m_purpose:
                purpose_lines.append(m_purpose.group(1).strip())
                continue
            m_usage = re.match(r'^#[:\s]*Usage:\s*(.+)$', s, re.IGNORECASE)
            if m_usage:
                usage_lines.append(m_usage.group(1).strip())
                continue
            if s.startswith("#:") and not re.match(r'^#:\s*(?:Name|Author|Date|Version):', s):
                cont = s[2:].strip()
                if cont:
                    if usage_lines:
                        usage_lines.append(cont)
                    elif purpose_lines:
                        purpose_lines.append(cont)
        else:
            break

    if not purpose_lines:
        purpose_lines = [f"Wintersys Agile Deployment Toolkit script ({filename})."]
    if not usage_lines:
        usage_lines = [f"{filename} [options]", f"{filename} [-h|--help]"]
    elif not any("-h" in u or "--help" in u for u in usage_lines):
        usage_lines.append(f"{filename} [-h|--help]")

    return purpose_lines, usage_lines, body_start


def build_wintersys_header(filename: str, purpose_lines: list[str], usage_lines: list[str]) -> str:
    header = [
        "#!/bin/sh",
        f"#: Name:        {filename}",
        f"#: Purpose:     {purpose_lines[0]}",
    ]
    for p in purpose_lines[1:]:
        header.append(f"#:              {p}")

    header.extend([
        "#: Author:      Peter Winter",
        "#: Date:        16/12/2026",
        "#: Version:     1.0",
        "#:",
        f"#: Usage:       {usage_lines[0]}",
    ])
    for u in usage_lines[1:]:
        header.append(f"#:              {u}")

    header.extend([
        "###################################################################################",
        "# License Agreement:",
        "# This file is part of The Wintersys Agile Deployment Toolkit.",
        "# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify",
        "# it under the terms of the GNU General Public License as published by",
        "# the Free Software Foundation, either version 3 of the License, or",
        "# (at your option) any later version.",
        "# The Agile Deployment Toolkit is distributed in the hope that it will be useful,",
        "# but WITHOUT ANY WARRANTY; without even the implied warranty of",
        "# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the",
        "# GNU General Public License for more details.",
        "# You should have received a copy of the GNU General Public License",
        "# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.",
        "####################################################################################",
        "",
    ])
    return "\n".join(header)
def replace_binaries_in_line(
    line: str,
    bin_map: dict[str, tuple[str, str]],
    filepath: str,
    lineno: int,
    audit_entries: list[str],
) -> str:
    if line.lstrip().startswith("#"):
        return line

    risky_keywords = ("eval ", "ssh ", "sudo ", "su ", "crontab", "/etc/cron")
    is_risky_context = any(k in line for k in risky_keywords)

    parts = line.split("'")
    for idx in range(len(parts)):
        part = parts[idx]
        if idx % 2 == 1:
            for m in BINARY_PATH_RE.finditer(part):
                if m.group(2) not in SKIP_BINARIES:
                    audit_entries.append(
                        f"[SINGLE-QUOTE KEPT LITERAL] {filepath}:{lineno}: {line.strip()}"
                    )
            continue

        def _sub_fn(match: re.Match) -> str:
            full_path, bin_name = match.group(1), match.group(2)
            if bin_name in SKIP_BINARIES:
                return full_path
            prefix = part[:match.start()]
            if FILE_TEST_PREFIX_RE.search(prefix):
                audit_entries.append(
                    f"[FILE-TEST PATH KEPT]       {filepath}:{lineno}: {line.strip()}"
                )
                return full_path
            var_name = sanitize_var_name(bin_name)
            bin_map[var_name] = (bin_name, full_path)
            if is_risky_context:
                audit_entries.append(
                    f"[SUBSHELL/REMOTE REVIEW]    {filepath}:{lineno}: {line.strip()}"
                )
            return f'"${{{var_name}}}"'

        parts[idx] = BINARY_PATH_RE.sub(_sub_fn, part)

    return "'".join(parts)


def detect_repo_roots(base_dir: Path) -> list[Path]:
    subdirs = [
        d for d in base_dir.iterdir()
        if d.is_dir() and (
            (d / "utilities").is_dir()
            or (d / "helpers").is_dir()
            or (d / "services").is_dir()
            or (d / "installation").is_dir()
        )
    ]
    return sorted(subdirs) if subdirs else [base_dir]


def determine_env_relpath(repo_root: Path) -> str:
    if (repo_root / "utilities").is_dir():
        return "utilities/config/Environment.sh"
    if (repo_root / "helpers").is_dir():
        return "helpers/services/Environment.sh"
    return "Environment.sh"


def generate_environment_file(
    env_path: Path, env_relpath: str, bin_map: dict[str, tuple[str, str]], dry_run: bool
) -> None:
    lines = [
        "#!/bin/sh",
        "#: Name:        Environment.sh",
        "#: Purpose:     Centralized POSIX binary path resolution for The Wintersys Agile Deployment Toolkit.",
        "#: Author:      Peter Winter",
        "#: Date:        16/12/2026",
        "#: Version:     1.0",
        "#:",
        f'#: Usage:       . "${{HOME}}/{env_relpath}"',
        "###################################################################################",
        "# License Agreement:",
        "# This file is part of The Wintersys Agile Deployment Toolkit.",
        "# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify",
        "# it under the terms of the GNU General Public License as published by",
        "# the Free Software Foundation, either version 3 of the License, or",
        "# (at your option) any later version.",
        "# The Agile Deployment Toolkit is distributed in the hope that it will be useful,",
        "# but WITHOUT ANY WARRANTY; without even the implied warranty of",
        "# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the",
        "# GNU General Public License for more details.",
        "# You should have received a copy of the GNU General Public License",
        "# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.",
        "####################################################################################",
        "",
        'export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"',
        "",
    ]

    for var_name in sorted(bin_map.keys()):
        bin_name, default_path = bin_map[var_name]
        lines.append(f'{var_name}="$(command -v {bin_name} 2>/dev/null || printf \'{default_path}\')"')

    lines.append("")
    if not dry_run:
        env_path.parent.mkdir(parents=True, exist_ok=True)
        env_path.write_text("\n".join(lines), encoding="utf-8")
        os.chmod(env_path, 0o755)


def inject_help_and_env_source(body_lines: list[str], env_relpath: str, script_name: str) -> list[str]:
    if script_name == "Environment.sh":
        return body_lines

    body_text = "\n".join(body_lines)
    has_help = bool(re.search(r'^\s*if\s+\[\s*"?\$\{?1\}?"?\s*=\s*"-h"', body_text, re.MULTILINE))
    has_env_source = env_relpath in body_text

    result = []
    if not has_help:
        result.extend([
            'if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]',
            'then',
            '        grep \'^#:\' "$0" | cut -c 4-',
            '        exit 0',
            'fi',
            '',
        ])

    injected_env = has_env_source
    home_assign_re = re.compile(r'^\s*HOME=.*homedir\.dat')

    for line in body_lines:
        result.append(line)
        if not injected_env and home_assign_re.match(line):
            result.append(f'[ -r "${{HOME}}/{env_relpath}" ] && . "${{HOME}}/{env_relpath}"')
            injected_env = True

    if not injected_env:
        insert_pos = len(result) - len(body_lines)
        fallback_source = [
            'if [ -r /home/homedir.dat ]; then',
            '        HOME="$(cat /home/homedir.dat)"',
            f'        [ -r "${{HOME}}/{env_relpath}" ] && . "${{HOME}}/{env_relpath}"',
            'fi',
            '',
        ]
        result[insert_pos:insert_pos] = fallback_source

    return result
def validate_posix_syntax(filepath: Path) -> tuple[bool, str]:
    try:
        proc = subprocess.run(
            ["/bin/sh", "-n", str(filepath)],
            capture_output=True,
            text=True,
            check=False,
        )
        return proc.returncode == 0, proc.stderr.strip()
    except FileNotFoundError:
        return True, ""


def refactor_repository(repo_root: Path, dry_run: bool) -> dict:
    env_relpath = determine_env_relpath(repo_root)
    env_abs_path = repo_root / env_relpath

    sh_files = sorted(p for p in repo_root.rglob("*.sh") if is_target_sh_file(p))
    bin_map: dict[str, tuple[str, str]] = {}
    audit_entries: list[str] = []
    syntax_failures: list[str] = []
    updated_count = 0

    for sh_file in sh_files:
        if sh_file.resolve() == env_abs_path.resolve():
            continue

        original_text = sh_file.read_text(encoding="utf-8", errors="replace")
        raw_lines = original_text.splitlines()

        purpose_lines, usage_lines, body_start = extract_header_metadata(raw_lines, sh_file.name)
        header_text = build_wintersys_header(sh_file.name, purpose_lines, usage_lines)

        body_text = convert_backticks_to_posix("\n".join(raw_lines[body_start:]))

        transformed_lines = []
        rel_display = sh_file.relative_to(repo_root.parent if repo_root.parent != repo_root else repo_root)
        header_line_count = len(header_text.splitlines())

        for idx, line in enumerate(body_text.splitlines(), start=1):
            line = modernize_control_structures_and_expr(line)
            line = replace_binaries_in_line(
                line, bin_map, str(rel_display), header_line_count + idx, audit_entries
            )
            transformed_lines.append(line)

        transformed_lines = inject_help_and_env_source(transformed_lines, env_relpath, sh_file.name)
        new_text = header_text + "\n".join(transformed_lines).rstrip() + "\n"

        if new_text != original_text:
            if not dry_run:
                sh_file.write_text(new_text, encoding="utf-8")
                ok, err = validate_posix_syntax(sh_file)
                if not ok:
                    sh_file.write_text(original_text, encoding="utf-8")
                    syntax_failures.append(f"[SYNTAX REVERTED] {rel_display}: {err}")
                    continue
            updated_count += 1

    for core_bin, core_path in [
        ("curl", "/usr/bin/curl"),
        ("jq", "/usr/bin/jq"),
        ("awk", "/usr/bin/awk"),
        ("sed", "/bin/sed"),
        ("grep", "/bin/grep"),
        ("tar", "/bin/tar"),
        ("sha256sum", "/usr/bin/sha256sum"),
    ]:
        bin_map.setdefault(sanitize_var_name(core_bin), (core_bin, core_path))

    generate_environment_file(env_abs_path, env_relpath, bin_map, dry_run)

    return {
        "repo": repo_root.name,
        "env_file": env_relpath,
        "total_sh": len(sh_files),
        "updated": updated_count,
        "binaries_mapped": len(bin_map),
        "audit_entries": audit_entries,
        "syntax_failures": syntax_failures,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Refactor Wintersys ADT .sh scripts to modern POSIX sh.")
    parser.add_argument(
        "target_dir",
        nargs="?",
        default=".",
        help="Path to repository or parent folder containing adt-*-scripts directories",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Preview changes and generate audit report without modifying files",
    )
    args = parser.parse_args()

    base_dir = Path(args.target_dir).resolve()
    if not base_dir.is_dir():
        print(f"Error: Directory not found: {base_dir}", file=sys.stderr)
        sys.exit(1)

    repos = detect_repo_roots(base_dir)
    all_audits = []
    all_failures = []

    mode_label = "DRY RUN" if args.dry_run else "LIVE REFACTOR"
    print(f"=== Wintersys ADT POSIX Refactoring ({mode_label}) ===\n")

    for repo in repos:
        stats = refactor_repository(repo, dry_run=args.dry_run)
        print(
            f"Repo: {stats['repo']}\n"
            f"  - .sh scripts scanned : {stats['total_sh']}\n"
            f"  - .sh scripts updated : {stats['updated']}\n"
            f"  - Environment file    : {stats['env_file']} ({stats['binaries_mapped']} binaries mapped)\n"
            f"  - Syntax reversions   : {len(stats['syntax_failures'])}\n"
        )
        all_audits.extend(stats["audit_entries"])
        all_failures.extend(stats["syntax_failures"])

    report_path = base_dir / "REFACTOR_AUDIT_REPORT.txt"
    report_lines = [
        "WINTERSYS ADT POSIX REFACTORING AUDIT REPORT",
        "============================================",
        f"Mode: {mode_label}",
        f"Total Edge-Case Lines Flagged: {len(all_audits)}",
        f"Total Syntax Reversions:       {len(all_failures)}",
        "",
    ]
    if all_failures:
        report_lines.append("--- SYNTAX FAILURES (AUTO-REVERTED TO ORIGINAL) ---")
        report_lines.extend(all_failures)
        report_lines.append("")

    report_lines.append("--- EDGE-CASE QUOTING / SUBSHELL / FILE-TEST AUDIT ---")
    report_lines.extend(all_audits if all_audits else ["No edge-case lines detected."])

    report_path.write_text("\n".join(report_lines) + "\n", encoding="utf-8")
    print(f"Audit report written to: {report_path}")


if __name__ == "__main__":
    main()
