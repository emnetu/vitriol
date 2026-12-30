#!/bin/sh
# Puts the built game online: GitHub Pages serves the gh-pages branch at https://emnetu.github.io/vitriol/
# The branch holds only the built page and the gameplay video. Run ./build.sh first if the game changed.
set -eu
cd "$(dirname "$0")"
remote="${1:-origin}"
page=$(git hash-object -w dist/index.html)
video=$(git hash-object -w docs/gameplay.mp4)
plain=$(git hash-object -w --stdin </dev/null)
tree=$(printf '100644 blob %s\t%s\n' "$plain" .nojekyll "$video" gameplay.mp4 "$page" index.html | git mktree)
if git fetch -q "$remote" gh-pages 2>/dev/null; then
    old=$(git rev-parse FETCH_HEAD)
    [ "$(git rev-parse "$old^{tree}")" = "$tree" ] && { echo "Already up to date"; exit 0; }
    new=$(git commit-tree "$tree" -p "$old" -m "Publish the game from $(git rev-parse --short HEAD)")
else
    new=$(git commit-tree "$tree" -m "Publish the game from $(git rev-parse --short HEAD)")
fi
git push "$remote" "$new:refs/heads/gh-pages"
