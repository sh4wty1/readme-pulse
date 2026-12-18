# 📡 readme-pulse

<div align="center">

![Bash](https://img.shields.io/badge/Bash-121011?style=for-the-badge&logo=gnubash&logoColor=white)
&nbsp;
![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-2088FF?style=for-the-badge&logo=githubactions&logoColor=white)
&nbsp;
![GitHub API](https://img.shields.io/badge/GitHub_REST_API-181717?style=for-the-badge&logo=github&logoColor=white)

</div>

---

> Live section for your GitHub profile README. Bash + curl + jq. No runtime, no dependencies, no build.

Once a day, a GitHub Action calls the GitHub REST API and rewrites **only** the block between two markers in your README. Everything else stays yours.

It renders four things:

- **Overview**: public repos, stars, followers, account year (badges)
- **Top Languages**: share by bytes of code (text bar chart)
- **Recently Pushed**: last pushed repos (table)
- **Latest Activity**: public events: pushes, PRs, issues, releases, stars

---

## ⚙️ Setup

### → 1. Add the markers

In your profile README (`<you>/<you>`), wherever the section should go:

```markdown
---

## 📡 Live Pulse

<!-- PULSE:START -->
<!-- PULSE:END -->
```

> Anything between the markers is overwritten. Outside them, nothing is touched.

### → 2. Add the workflow

Copy [`examples/pulse.yml`](examples/pulse.yml) to `.github/workflows/pulse.yml` in your profile repo.

### → 3. Run it

**Actions** → **pulse** → **Run workflow**. After that, it runs daily at 06:00 UTC.

> No token setup needed: the default job token reads public data and pushes the README.

---

## 🔧 Inputs

| Input | Default | What |
|:--|:--|:--|
| `user` | repo owner | Login to render |
| `token` | `github.token` | API + push token |
| `readme` | `README.md` | File to rewrite |
| `count` | `5` | Rows in repos / activity |
| `langs` | `6` | Languages in the chart |
| `commit` | `true` | `false` = rewrite only, no commit (bring your own push step) |

```yaml
- uses: sh4wty1/readme-pulse@v1
  with:
    count: 8
    langs: 4
```

---

## 🧠 How It Works

```text
pulse.sh
 ├─ check markers              no markers → exit 1, before any API call
 ├─ GET /users/{u}             profile counters
 ├─ GET /users/{u}/repos       all pages, forks dropped
 ├─ GET /repos/{r}/languages   one per repo → bytes summed
 ├─ GET /users/{u}/events/public
 ├─ render                     jq → markdown
 └─ awk                        swap block between markers
action.yml
 └─ commit + push              only if README changed
```

### → Run locally

```bash
PULSE_USER=<you> GITHUB_TOKEN=$(gh auth token) bash pulse.sh
```

> Needs `bash`, `curl`, `jq`, `awk`. Token optional, but without one the API allows 60 requests/hour.

---

## ⚠️ Limits

- **Public data only.** Private repos and private activity never show up.
- **Activity lines are generic.** Since 2025 the Events API ships trimmed payloads: no commit counts, no PR titles, no merge flag. Repeated lines collapse into one.
- **About one API call per repo, plus 4.** Fine on the job token (1,000 req/h). Repo listing caps at 1,000.
- **Profile repo skipped** in "Recently Pushed": the daily commit would pin it at the top.

---

## 💬 Support

Bugs, questions, ideas → [open an issue](https://github.com/sh4wty1/readme-pulse/issues).

---

## 📄 License

[MIT](LICENSE)
