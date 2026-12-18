#!/usr/bin/env bash
# readme-pulse: pulls public GitHub API data, rewrites the block between
# PULSE:START / PULSE:END markers in a README. Nothing outside the markers is touched.
#
# Deps: bash, curl, jq, awk (all preinstalled on GitHub-hosted Ubuntu runners).
#
# Env:
#   PULSE_USER    GitHub login to render                (required)
#   GITHUB_TOKEN  token for the API; optional, but unauthenticated = 60 req/h
#   PULSE_README  file to rewrite                       (default: README.md)
#   PULSE_COUNT   rows in repos/activity lists          (default: 5)
#   PULSE_LANGS   languages in the bar chart            (default: 6)

set -euo pipefail

: "${PULSE_USER:?PULSE_USER not set}"
README="${PULSE_README:-README.md}"
COUNT="${PULSE_COUNT:-5}"
LANGS="${PULSE_LANGS:-6}"
START='<!-- PULSE:START -->'
END='<!-- PULSE:END -->'

# Fail before any network call if the markers are missing.
grep -qF "$START" "$README" || { echo "no '$START' in $README" >&2; exit 1; }
grep -qF "$END"   "$README" || { echo "no '$END' in $README"   >&2; exit 1; }

# GET /$1 from the REST API. Token header only if a token exists.
api() {
  local auth=()
  [[ -n "${GITHUB_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
  curl -fsSL "${auth[@]}" \
    -H 'Accept: application/vnd.github+json' \
    -H 'X-GitHub-Api-Version: 2022-11-28' \
    "https://api.github.com/$1"
}

# --- fetch -------------------------------------------------------------------

user=$(api "users/$PULSE_USER")

# Owned public repos, all pages, forks dropped: forks are not the user's work.
repos='[]'
for page in $(seq 1 10); do                  # 10 pages x 100 = 1000 repos cap
  chunk=$(api "users/$PULSE_USER/repos?type=owner&per_page=100&page=$page")
  [[ $(jq length <<<"$chunk") -eq 0 ]] && break
  repos=$(jq -s 'add' <<<"$repos$chunk")
done
# Slimmed to used fields: keeps later jq calls small and fast.
repos=$(jq 'map(select(.fork | not) | {name, description, language, html_url,
                                       pushed_at, stargazers_count})' <<<"$repos")

# Bytes per language, summed across repos. One call per repo: the only
# endpoint with byte counts (repo.language is just the dominant one).
langs=$(jq -r '.[].name' <<<"$repos" | while read -r name; do
  api "repos/$PULSE_USER/$name/languages"
done | jq -s 'map(to_entries) | add // [] | group_by(.key)
              | map({key: .[0].key, value: (map(.value) | add)})')

events=$(api "users/$PULSE_USER/events/public?per_page=100")

# --- render ------------------------------------------------------------------
# Each block prints markdown to stdout; all of it lands in $block.

# Shields badge value: '-' and '_' are separators there, so they get doubled.
# Stars precomputed: passing $repos itself via --argjson can blow ARG_MAX.
render_stats() {
  local stars
  stars=$(jq 'map(.stargazers_count) | add // 0' <<<"$repos")
  jq -r --argjson stars "$stars" '
    def badge(k; v; color):                  # "label" is a jq keyword
      "![\(k)](https://img.shields.io/badge/\(k | gsub(" "; "_"))-\(v | tostring | gsub("-"; "--") | gsub("_"; "__"))-\(color)?style=for-the-badge)";
    "<div align=\"center\">\n",
    ([ badge("Public Repos"; .public_repos;    "0d1b2a"),
       badge("Stars";        $stars;           "e3b341"),
       badge("Followers";    .followers;       "238636"),
       badge("Since";        .created_at[0:4]; "6e40c9")
     ] | join("\n&nbsp;\n")),
    "\n</div>"' <<<"$user"
}

# Text bar chart inside a code block: renders the same everywhere, no images.
render_langs() {
  jq -r --argjson n "$LANGS" '
    (map(.value) | add // 0) as $total
    | if $total == 0 then "_No language data yet._" else
      (sort_by(-.value) | .[:$n]) as $top
      | ($top | map(.key | length) | max) as $w
      | "```text",
        ($top[] | (.value * 1000 / $total | round / 10) as $pct
                | ([($pct / 5 | round), 1] | max) as $fill  # 20 cells = 100%, min 1
                | ($pct | tostring) as $p
                | .key + (" " * ($w - (.key | length) + 3))
                  + ("█" * $fill) + ("░" * (20 - $fill))
                  + (" " * (7 - ($p | length))) + $p + "%"),
        "```"
      end' <<<"$langs"
}

# Most recently pushed repos. The profile repo (name == login) is skipped:
# this script pushes to it daily, so it would always sit on top.
# '|' in descriptions would break the table.
render_repos() {
  jq -r --argjson n "$COUNT" --arg me "$PULSE_USER" '
    "| Repo | About | Lang | Pushed |",
    "|:--|:--|:-:|:-:|",
    (map(select(.name | ascii_downcase != ($me | ascii_downcase)))
     | sort_by(.pushed_at) | reverse | .[:$n][]
     | (.description // "—" | gsub("\\|"; "\\|") | gsub("\n"; " ")) as $d
     | "| [\(.name)](\(.html_url)) | \(if ($d | length) > 70 then ($d[:67] + "...") else $d end)"
       + " | \(.language // "—") | \(.pushed_at[:10]) |")' <<<"$repos"
}

# Public events -> one line each. Since 2025 the Events API ships trimmed
# payloads (no commit counts, no PR titles/merge flag), so lines stay generic.
# Same text on the same repo collapses into one line: ten pushes = one row.
render_activity() {
  jq -r --argjson n "$COUNT" '
    def link: "[\(.)](https://github.com/\(.))";
    def cap:  (.[:1] | ascii_upcase) + .[1:];
    def line:
      .repo.name as $r | .payload as $p |
      if   .type == "PushEvent"         then "⬆️ Pushed to \($r | link) `\($p.ref | sub("^refs/heads/"; ""))`"
      elif .type == "PullRequestEvent"  then "🔀 \($p.action | cap) PR #\($p.number) in \($r | link)"
      elif .type == "IssuesEvent"       and ($p.action == "opened" or $p.action == "closed")
                                        then "📌 \($p.action | cap) issue #\($p.issue.number) in \($r | link)"
      elif .type == "IssueCommentEvent" then "💬 Commented on #\($p.issue.number) in \($r | link)"
      elif .type == "CreateEvent"       and $p.ref_type == "repository"
                                        then "🆕 Created \($r | link)"
      elif .type == "PublicEvent"       then "🌍 Open-sourced \($r | link)"
      elif .type == "ReleaseEvent"      then "🏷️ Released `\($p.release.tag_name)` of \($r | link)"
      elif .type == "ForkEvent"         then "🍴 Forked \($r | link)"
      elif .type == "WatchEvent"        then "⭐ Starred \($r | link)"
      else empty end;
    [ .[] | {text: line, date: .created_at[:10]} ]
    | reduce .[] as $e ([]; if any(.[]; .text == $e.text) then . else . + [$e] end)
    | if length == 0 then "_No public activity lately._"
      else .[:$n][] | "- \(.text) <sub>\(.date)</sub>" end' <<<"$events"
}

# Rendered into vars first: a failing $(...) inside the heredoc would be
# swallowed silently; as a plain assignment, set -e aborts the run.
stats=$(render_stats)
top_langs=$(render_langs)
recent=$(render_repos)
activity=$(render_activity)

block=$(cat <<EOF

### → Overview

$stats

### → Top Languages

> By bytes of code across public repos

$top_langs

### → Recently Pushed

$recent

### → Latest Activity

$activity

<div align="right"><sub>Auto-updated via GitHub API · $(date -u '+%Y-%m-%d %H:%M UTC')</sub></div>

EOF
)

# --- write -------------------------------------------------------------------
# Keep marker lines, swap what's between. $block goes via file: awk -v would
# mangle backslashes.

tmp=$(mktemp)
printf '%s\n' "$block" > "$tmp.block"
awk -v start="$START" -v end="$END" -v src="$tmp.block" '
  index($0, start) { print; while ((getline l < src) > 0) print l; skip = 1; next }
  index($0, end)   { skip = 0 }
  !skip' "$README" > "$tmp"
mv "$tmp" "$README"
rm -f "$tmp.block"

echo "pulse: $README updated for $PULSE_USER"
