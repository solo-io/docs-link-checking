#!/usr/bin/env bash
# Fail when built HTML mentions a host or path listed in retired-hosts.txt.
# Lychee cannot catch these: it skips URLs in code blocks and judges a URL by
# its response, and a retired host can still respond.
#
# Usage: check-retired-hosts.sh <public_dir> [exclude_regex]
#   exclude_regex: skip pages whose path (relative to public_dir) matches.
#   RETIRED_HOSTS_FILE: use a list other than the one next to this script.
#
# stdout: one `<page>\t<match>\t<use instead>` line per finding.
# Exit 0: none found. Exit 1: findings. Exit 2: bad input or a broken list.
set -euo pipefail

PUBLIC_DIR="${1:?Usage: check-retired-hosts.sh <public_dir> [exclude_regex]}"
[ -d "$PUBLIC_DIR" ] || { echo "check-retired-hosts: '$PUBLIC_DIR' is not a directory" >&2; exit 2; }
EXCLUDE_REGEX="${2-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOSTS_FILE="${RETIRED_HOSTS_FILE:-$SCRIPT_DIR/retired-hosts.txt}"
[ -f "$HOSTS_FILE" ] || { echo "check-retired-hosts: list '$HOSTS_FILE' not found" >&2; exit 2; }

set +e
FINDINGS=$(
  find "$PUBLIC_DIR" -type f -name '*.html' -print0 |
    HOSTS_FILE="$HOSTS_FILE" PUBLIC_DIR="$PUBLIC_DIR" EXCLUDE_REGEX="$EXCLUDE_REGEX" perl -0 -ne '
      BEGIN {
        open(my $fh, "<", $ENV{HOSTS_FILE}) or die "cannot read $ENV{HOSTS_FILE}: $!\n";
        local $/ = "\n";   # -0 makes NUL the record separator; the list is line-based
        while (my $line = <$fh>) {
          chomp $line;
          next if $line =~ /^\s*(#|$)/;
          my ($re, $hint) = split /\s+/, $line, 2;
          die "$ENV{HOSTS_FILE} line $.: no replacement after the regex\n" unless defined $hint && length $hint;
          my $qr = eval { qr/$re/i } or die "$ENV{HOSTS_FILE} line $.: bad regex: $@";
          push @rules, [$qr, $hint];
        }
        die "$ENV{HOSTS_FILE}: no entries\n" unless @rules;
        ($root = $ENV{PUBLIC_DIR}) =~ s{/+$}{};
        $skip = length $ENV{EXCLUDE_REGEX} ? qr/$ENV{EXCLUDE_REGEX}/ : undef;
      }
      chomp(my $file = $_);
      (my $rel = $file) =~ s{^\Q$root\E/}{};
      next if $skip && $rel =~ $skip;
      open(my $in, "<", $file) or next;
      my $text = do { local $/; <$in> };
      # Block tags become a space so neighboring blocks do not run together.
      # Other tags are removed, so a URL that syntax highlighting split across
      # <span>s is whole again. Attribute values go with the tags.
      $text =~ s{</?(?:p|div|li|ul|ol|dl|dt|dd|tr|td|th|table|thead|tbody|br|hr|h[1-6]|pre|code|blockquote|section|article|aside|nav|header|footer|main|figure|figcaption|details|summary)\b[^>]*>}{ }gi;
      $text =~ s/<[^>]*>//g;
      # Decode a few encodings of "/" and "." only; other entities stay as-is.
      $text =~ s/&#x2f;|&#47;/\//gi;
      $text =~ s/&period;|&#46;/./gi;
      my %seen;
      for my $rule (@rules) {
        my ($re, $hint) = @$rule;
        # A match ends at whitespace, quotes, a backtick, or "&" (an entity
        # such as &#10;), so one URL is reported once per page.
        while ($text =~ /($re[^\s&<>"\x27`]*)/g) {
          (my $m = $1) =~ s/[.,;:)\]]+$//;
          print "$rel\t$m\t$hint\n" unless $seen{$m}++;
        }
      }
    '
)
status=$?
set -e
if [ "$status" -ne 0 ]; then
  echo "check-retired-hosts: scan failed (exit $status), see the error above" >&2
  exit 2
fi

found=0
[ -n "$FINDINGS" ] && found=$(printf '%s\n' "$FINDINGS" | grep -c .)
[ -n "${GITHUB_OUTPUT:-}" ] && echo "retired_hosts=$found" >> "$GITHUB_OUTPUT"

if [ "$found" -gt 0 ]; then
  printf '%s\n' "$FINDINGS"
  {
    echo "Retired hosts ($found):"
    printf '%s\n' "$FINDINGS" | awk -F'\t' '{ printf "  - %s: %s (use %s)\n", $1, $2, $3 }'
  } >&2
  exit 1
fi
echo "check-retired-hosts: none found in $PUBLIC_DIR" >&2
exit 0
