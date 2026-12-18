# Releasing

Users pin the moving major tag `sh4wty1/readme-pulse@v1`, so a change only reaches them once `v1` points at it.

1. Commit and push to `main`.
2. Move the major tag: `git tag -f v1 && git push -f origin v1`.
3. Create a release with a full version tag, for example `gh release create v1.0.1 --target main --notes "..."`.
4. On GitHub, open the release, click **Edit**, keep **Publish this Action to the GitHub Marketplace** checked and click **Update release**. The [Marketplace listing](https://github.com/marketplace/actions/readme-pulse) shows the latest release. There is no API to do this step.

A breaking change to an input or to the rendered section gets a new major version: `v2`, with `v1` left where it is.

To test a change without waiting for the daily cron, run it by hand on the profile repo: **Actions → pulse → Run workflow**, or `gh workflow run pulse -R <user>/<user>`.
