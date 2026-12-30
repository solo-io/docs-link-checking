# docs-link-checking
Common files used to check links in content in different repos.

## Retired hosts

`check-retired-hosts.sh` fails when the built HTML uses a host or path listed
in `retired-hosts.txt`, including in code blocks, which Lychee skips.
`generate-link-report.sh` runs it when you pass the built site as its third
argument.

To add an entry, add a line to `retired-hosts.txt`: a regex, a space, and what
to use instead. List only what was retired. For example,
`registry.istio.io/release` is retired, but `registry.istio.io/testing` still
works.
