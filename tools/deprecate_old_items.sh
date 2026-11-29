#!/usr/bin/env bash
# Stages the final update of the four original Photon Sword Workshop items: Photon Sword was replaced by a new item
# on its Style Framework version (2026-11-26), the two NPC patches folded into it, and Photon Sword Forms discontinued. Each is rebuilt exactly as its last release (its git tag), under its old id=,
# with "[DEPRECATED]" before its title, a deprecation notice in its mod list description, and a Workshop description
# cut to the notice, its heading and its opening paragraph. Uploading it changes only the text. Nothing is uploaded here: the in-game uploader does that, from ~/Zomboid/Workshop.
#
#   tools/deprecate_old_items.sh          stage them in ~/Zomboid/Workshop/<MOD>_Deprecated
#   tools/deprecate_old_items.sh --clean  remove the staged copies after uploading (the game loads mods from
#                                         ~/Zomboid/Workshop too, so a staged old PhotonSword would sit beside the new)
#
# Run it after the new items are uploaded and their ids recorded (./release.sh, upload, ./release.sh --sync-ids):
# the notices link to it, so it refuses to run until PhotonSword has its new id in the repo. Photon Sword Forms has no
# new item: it was discontinued on 2026-11-27 (it can't run beside the current Photon Sword, nor with Senator's
# Martial Arms as it is now), so its notice says so and points to the new Photon Sword.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
staging="${UPLOAD_DIR:-$HOME/Zomboid/Workshop}"

# MOD TAG OLD_ID
ITEMS=(
    "PhotonSword photonsword-v0.4.1 3839907069"
    "PhotonSwordForms photonswordforms-v0.1.2 3839908379"
    "PhotonSwordALife photonswordalife-v0.1.2 3839909813"
    "PhotonSwordBandits photonswordbandits-v0.1.2 3839910332"
)

if [ "${1:-}" = "--clean" ]; then
    for entry in "${ITEMS[@]}"; do
        read -r mod _ _ <<<"$entry"
        if [ -d "$staging/${mod}_Deprecated" ]; then
            rm -rf "$staging/${mod}_Deprecated"
            echo "Removed $staging/${mod}_Deprecated"
        fi
    done
    exit 0
fi

new_id() {
    grep -m1 '^id=' "$root/$1/workshop.txt" | cut -d= -f2- || true
}
sword="$(new_id PhotonSword)"
if [ -z "$sword" ] || [ "$sword" = 3839907069 ]; then
    echo "ERROR: upload the new Photon Sword item first and record its id" \
        "(./release.sh, upload, ./release.sh --sync-ids): the notices link to it" >&2
    exit 1
fi
link() {
    echo "https://steamcommunity.com/sharedfiles/filedetails/?id=$1"
}

for entry in "${ITEMS[@]}"; do
    read -r mod tag old <<<"$entry"
    case "$mod" in
        PhotonSword)
            notice="[b]Deprecated: this item is no longer updated.[/b] Photon Sword now builds on Style Framework and lives in a new item: [url=$(link "$sword")]$(link "$sword")[/url]. This version stays here for saves that use it; unsubscribe from it before subscribing to the new one."
            short="Deprecated: no longer updated. The new Photon Sword item builds on Style Framework (Workshop item $sword)."
            ;;
        PhotonSwordForms)
            notice="[b]Discontinued: this item is no longer updated, and has no replacement.[/b] It works only with the original Photon Sword item, and can't run beside the new Photon Sword ([url=$(link "$sword")]$(link "$sword")[/url]), which has a fighting style of its own through Style Framework. This version stays here for saves that use it; unsubscribe from it before subscribing to the new Photon Sword."
            short="Discontinued: no longer updated, no replacement. It works only with the original Photon Sword; the new Photon Sword (Workshop item $sword) has its own fighting style."
            ;;
        *)
            notice="[b]Deprecated: no longer needed.[/b] The new Photon Sword item arms Echoes of Humanity, Project A-Life and Bandits NPCs itself, through Style Framework: [url=$(link "$sword")]$(link "$sword")[/url]. This patch works only with the original Photon Sword item and is no longer updated."
            short="Deprecated: no longer needed. The new Photon Sword item (Workshop item $sword) supports these NPCs itself."
            ;;
    esac
    git -C "$root" rev-parse -q --verify "refs/tags/$tag" >/dev/null || { echo "ERROR: no tag $tag" >&2; exit 1; }
    out="$staging/${mod}_Deprecated"
    rm -rf "$out"
    mkdir -p "$out"
    git -C "$root" archive "$tag" "$mod" | tar -x -C "$out" --strip-components=1
    txt="$out/workshop.txt"
    [ "$(grep -m1 '^id=' "$txt" | cut -d= -f2-)" = "$old" ] || { echo "ERROR: $tag's $mod isn't item $old" >&2; exit 1; }
    python3 -I - "$txt" "$notice" <<'PY'
import sys
path, notice = sys.argv[1], sys.argv[2]
# The description becomes the notice, then the old heading and opening paragraph (the first two description lines):
# a retired item needs no manual, and the full old text plus the notice would pass Steam's 8000 bytes.
lines = open(path, encoding="utf-8").read().split("\n")
out, kept = [], 0
for line in lines:
    if line.startswith("title=") and not line.startswith("title=[DEPRECATED]"):
        line = "title=[DEPRECATED] " + line[len("title="):]
    if line.startswith("description="):
        if kept == 0:
            out += ["description=" + notice, "description="]
        kept += 1
        if kept > 2:
            continue
    out.append(line)
open(path, "w", encoding="utf-8").write("\n".join(out))
PY
    info="$(find "$out/Contents/mods/$mod" -path '*/42/mod.info' | head -1)"
    python3 -I - "$info" "$short" <<'PY'
import sys
path, short = sys.argv[1], sys.argv[2]
lines = open(path, encoding="utf-8").read().split("\n")
for i, line in enumerate(lines):
    if line.startswith("description="):
        lines[i] = "description=" + short + " <LINE><LINE>" + line[len("description="):]
        break
open(path, "w", encoding="utf-8").write("\n".join(lines))
PY
    echo "Staged $mod ($tag, item $old) in $out"
done
echo "Upload each <MOD>_Deprecated from the game's Workshop menu, then run: tools/deprecate_old_items.sh --clean"
