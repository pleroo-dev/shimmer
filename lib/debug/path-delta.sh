#!/usr/bin/env sh
# shellcheck shell=sh
#
# lib/debug/path-delta.sh
# Calculates compact ~PATH summaries between SHIMMER_PRE_PATH and current $PATH.
# Emits:
#   ~PATH: +<dir>          for added paths
#   ~PATH: -<dir>          for removed paths
#   ~PATH: <d1> <-> <d2>   for reordered pairs (in post-state order)
# Silent and exits 0 when PATH is unchanged.

_pre="${SHIMMER_PRE_PATH:-}"
_post="${PATH:-}"

if test "${_pre}" = "${_post}"; then
  exit 0
fi

# Use awk to process path deltas portably
awk -v pre="${_pre}" -v post="${_post}" '
BEGIN {
  # Split pre into array
  n_pre = split(pre, arr_pre, ":")
  for (i = 1; i <= n_pre; i++) {
    p = arr_pre[i]
    if (p == "") continue
    pre_seen[p] = 1
    pre_order[p] = i
  }

  # Split post into array
  n_post = split(post, arr_post, ":")
  for (i = 1; i <= n_post; i++) {
    p = arr_post[i]
    if (p == "") continue
    post_seen[p] = 1
    post_order[p] = i
  }

  has_delta = 0

  # Report added directories
  for (i = 1; i <= n_post; i++) {
    p = arr_post[i]
    if (p == "") continue
    if (!(p in pre_seen)) {
      print "~PATH: +" p
      has_delta = 1
    }
  }

  # Report removed directories
  for (i = 1; i <= n_pre; i++) {
    p = arr_pre[i]
    if (p == "") continue
    if (!(p in post_seen)) {
      print "~PATH: -" p
      has_delta = 1
    }
  }

  # Check for reordering among mutually existing elements
  reorder_count = 0
  for (i = 1; i <= n_post; i++) {
    p1 = arr_post[i]
    if (p1 == "" || !(p1 in pre_seen)) continue
    for (j = i + 1; j <= n_post; j++) {
      p2 = arr_post[j]
      if (p2 == "" || !(p2 in pre_seen)) continue
      # If p1 appears before p2 in post, but after p2 in pre:
      if (pre_order[p1] > pre_order[p2]) {
        print "~PATH: " p1 " <-> " p2
        has_delta = 1
      }
    }
  }
}
'
