# Clipboard on `asus` (NixArch) — why nvim yank doesn't reach the clipboard

Diagnosed 2026-12-12 on `asus` (Synergy screen `golf-7126e0b0`, 192.168.1.11),
while attached over `ssh` from **foxtrot** (192.168.1.29) inside tmux.

Short version: **three independent faults stack up.** The fix for one of them is
already written in `modules/neovim.nix` but has never been deployed, the second
is a tmux option that silently eats the escape sequence the fix relies on, and
the third is what blocks `home-manager switch` from installing the fix.

---

## 1. The setup, and why it is different from macOS

| | macOS (`alpha`) | NixArch (`asus` / `golf`) |
| --- | --- | --- |
| Where nvim runs | locally, in the terminal in front of you | on `asus`, over `ssh` |
| Where the terminal runs | same machine | **foxtrot**, a different host |
| Multiplexer in between | none | tmux |
| Clipboard tool | `pbcopy`/`pbpaste`, always available | `xclip`, needs an X display |
| `$DISPLAY` in the nvim process | irrelevant | **empty** |

On macOS, nvim writes to `pbcopy` and the bytes land in the clipboard of the
machine you are physically typing on. There is no network, no multiplexer and no
X server in the path, so none of the failure modes below can occur. That is the
whole reason `MacOS/.config/nix/modules/neovim.nix` is three lines and this file
exists.

On `asus` the yanked text has to cross **two** boundaries to reach you: out of
nvim, and off the host. Each boundary has its own broken link.

---

## 2. Why `tmux` copy works but nvim yank does not

This asymmetry is the most confusing part, and it has a precise cause.

tmux's own copy-mode binding is

```
bind-key -T copy-mode-vi y send-keys -X copy-pipe-and-cancel "xclip -i -selection clipboard > /dev/null 2>&1"
```

The `xclip` half of that **also fails** — it just fails invisibly, redirected to
`/dev/null`. What actually delivers your text is the other half:
`copy-pipe-and-cancel` sets a *tmux buffer*, and tmux then emits an **OSC 52**
escape to the terminal that owns your session — the ghostty on foxtrot. No X
display required, no network hop of its own: the escape rides the same ssh pty
you are already looking at.

nvim cannot use that same road, because of `set-clipboard`:

```
$ tmux show-options -gv set-clipboard
external
```

tmux's three values mean:

| value | tmux → terminal (tmux's own copy) | application → tmux → terminal (nvim's OSC 52) |
| --- | --- | --- |
| `off` | no | no |
| `external` ← **current, and the tmux default** | **yes** | **no — silently discarded** |
| `on` | yes | yes |

Under `external`, `input_osc_52()` returns early and the escape is dropped on
the floor. Verified directly on this machine's live tmux server (3.5a):

```bash
# in a scratch pane, emit OSC 52 and see whether tmux notices
printf '\033]52;c;'"$(printf OSC52PROBE | base64)"'\007'

#   set-clipboard=external  -> tmux list-buffers: no new buffer
#   set-clipboard=on        -> tmux list-buffers: buffer "OSC52PROBE"
```

**So: tmux is allowed to speak OSC 52 on its own behalf, but refuses to relay it
for nvim.** That single option is the entire difference between the two paths.

> The comment currently in `modules/neovim.nix` claims the opposite — "tmux
> relays the escape rather than eating it because set-clipboard is `external`".
> That is wrong, and it is why the OSC 52 half of the provider was believed to be
> covering for xclip when in fact nothing was getting through.

---

## 3. Why the `xclip` half fails too

`asus` *does* have a running X server and `xclip` *does* work on it:

```bash
$ ls /tmp/.X11-unix/            # X0  -> Xorg :0 is live (lightdm + i3)
$ DISPLAY=:0 XAUTHORITY=~/.Xauthority xclip -selection clipboard -o
test-1797107047                 # round-trips fine
```

But the nvim process has no `DISPLAY`. Not merely unset — tmux records it as
**explicitly unset** for the whole session:

```bash
$ tmux show-environment
-DISPLAY
-XAUTHORITY
SSH_CONNECTION=192.168.1.29 59312 192.168.1.11 22
```

The leading `-` is tmux's "this variable is deliberately absent" marker. It gets
there because the tmux *server* was first started from an ssh login, which has
no X environment, and `update-environment` then pins that absence into the
session. Re-attaching later from a local ghostty does **not** repair an already
running nvim; the session environment is only re-read when a pane is created.

So `xclip` runs, dies with `Can't open display: (null)`, and nvim's
command-based clipboard provider swallows the non-zero exit without a word. A
yank looks like it succeeded and simply never leaves the buffer.

`modules/neovim.nix` already contains the fix for this — it resolves the display
from the `/tmp/.X11-unix/X*` socket and falls back to `~/.Xauthority`. Which
brings us to the real reason nothing works:

---

## 4. The fix exists in the repo and was never installed

```bash
$ ls -l ~/.config/bvim-local/clipboard.lua
... -> /nix/store/frl5r2xi...-home-manager-files/.config/bvim-local/clipboard.lua

$ cat ~/.config/bvim-local/clipboard.lua
vim.g.clipboard = { name = "xclip", copy = { ["+"] = { "env", "-u", ... } } ... }
```

That is the **old, xclip-only** provider: no display resolution, no OSC 52, no
error reporting. The version in the repo — with all three — is newer:

| | date |
| --- | --- |
| deployed home-manager generation (`profile-55-link`) | **2026-11-08** |
| `07b259e 🫣 (fix): clipboard in golf computer` | **2026-11-14** |

Six days apart. The fix was committed and never switched in.

### Why the switch fails: `/tmp` is a 2.9 GB tmpfs

```
error: Cannot build '/nix/store/...-opencode-node_modules-2.2.5.drv'.
       > warn: ENOSPC extracting tarball from @anthropic-ai/claude-agent-sdk-linux-x64
       > 1338 packages installed [558.37s]
       > Failed to install 89 packages
error: Cannot build '/nix/store/...-home-manager-path.drv'. Reason: 1 dependency failed.
error: Cannot build '/nix/store/...-home-manager-generation.drv'. Reason: 1 dependency failed.
```

```
$ df -h /tmp /
tmpfs       2.9G  588K  2.9G   1% /tmp
/dev/sda2   699G  177G  522G  26% /
```

`unstable-pkgs.opencode` (added in `e21644a`, pulled into
`modules/ai-support.nix`) runs a 1338-package `bun install` in the build
sandbox. Builds go through `nix-daemon` (active), whose `TMPDIR` defaults to
`/tmp` — 2.9 GB of RAM. It runs out, `opencode` fails, `home-manager-path`
fails, the generation fails, and **every unrelated change in the repo stops
deploying**, clipboard fix included. There is 522 GB free on `/`.

---

## 5. Summary of the causal chain

```
/tmp is a 2.9G tmpfs
  └─> opencode's bun install hits ENOSPC
        └─> home-manager switch fails since 2026-11-08
              └─> ~/.config/bvim-local/clipboard.lua is the stale xclip-only provider
                    ├─> xclip runs with no DISPLAY (tmux pins -DISPLAY) -> dies silently
                    └─> no OSC 52 fallback at all
                          └─> and even once deployed, tmux set-clipboard=external
                              discards nvim's OSC 52 anyway

meanwhile: tmux's own copy-pipe sets a tmux buffer, and tmux is permitted to
emit OSC 52 for itself under `external` -> that path works, hence the asymmetry
```

---

## 6. Plan

Ordered by dependency. Steps 1–3 are the fix; 4 is verification.

### Step 1 — unblock `home-manager switch` (needs root, outside home-manager)

Point the nix daemon's build directory at real disk instead of the tmpfs:

```bash
sudo tee -a /etc/nix/nix.conf >/dev/null <<'EOF'
# /tmp is a 2.9G tmpfs; large node_modules builds (opencode) hit ENOSPC there.
build-dir = /var/tmp
EOF
sudo systemctl restart nix-daemon
```

`build-dir` exists in nix ≥ 2.25 (this host runs 2.29). If you would rather not
touch `nix.conf`, the equivalent is a systemd drop-in setting
`Environment=TMPDIR=/var/tmp` on `nix-daemon.service`.

Fallback if `opencode` still refuses to build: comment out
`unstable-pkgs.opencode` in `modules/ai-support.nix`, switch, and restore it
later. It should not be allowed to hold the whole generation hostage.

### Step 2 — let tmux relay nvim's OSC 52

In `modules/tmux.nix`, after the `source` line in `extraConfig`:

```
set -g set-clipboard on
```

This is the key change. `on` keeps everything `external` already did and
additionally forwards OSC 52 written by applications — which is exactly the
road nvim needs, and the one tmux has been using for itself all along.

### Step 3 — correct `modules/neovim.nix`

The provider code is right; only the comment is wrong. Replace the claim that
`external` relays the escape with the actual requirement (`set-clipboard on`),
and cross-reference `modules/tmux.nix` so the two are not decoupled again.

### Step 4 — verify

```bash
home-manager switch                  # must now succeed
tmux kill-server                     # pick up set-clipboard=on; or: tmux set -g set-clipboard on
readlink ~/.config/bvim-local/clipboard.lua   # store path must change
grep -c osc52 ~/.config/bvim-local/clipboard.lua   # > 0
```

Then, in nvim on `asus`: `yy`, and paste into something on **foxtrot**. It should
arrive immediately, with no cursor switch.

`:checkhealth` will report the provider as `xclip+osc52`. The two targets are
deliberately different and both fire on every yank:

- **OSC 52** → the clipboard of the terminal in front of you (ghostty on
  foxtrot), instantly.
- **xclip** → `asus`'s own X clipboard, which Synergy's `clipboardSharing` then
  carries to the other screens on the next cursor switch. Useful when you are
  physically at `asus`; confirm the server has clipboard sharing enabled.

Paste still prefers xclip, because OSC 52 reads block on a terminal reply and
make ghostty prompt (`clipboard-read` defaults to `ask`).

### Immediate workaround, no rebuild required

To confirm the diagnosis before doing any of the above:

```bash
tmux set -g set-clipboard on
```

then inside nvim:

```vim
:lua local o = require("vim.ui.clipboard.osc52") vim.g.clipboard = { name = "osc52", copy = { ["+"] = o.copy("+"), ["*"] = o.copy("*") }, paste = { ["+"] = o.paste("+"), ["*"] = o.paste("*") } }
```

Yank, then paste on foxtrot. If that works, steps 1–3 are just making it
permanent.

---

## 7. Things that look like the problem and are not

- **`xclip` missing or broken.** It is installed and round-trips fine once given
  `DISPLAY=:0` and `~/.Xauthority`. Tested above.
- **No X server on `asus`.** There is one: `Xorg :0` under lightdm, with i3.
- **`~/.Xauthority` being the wrong cookie.** It is the right one here.
  (foxtrot is the host where the cookie lives under
  `/run/user/1000/gdm/Xauthority` instead — do not copy that detail over.)
- **`allow-passthrough`.** Off, and irrelevant: tmux parses OSC 52 natively, it
  does not need DCS passthrough.
- **Synergy clipboard sharing.** It works, but it is cursor-switch-triggered and
  was never the mechanism nvim was relying on.
- **The `env -u LD_LIBRARY_PATH` wrapper** around `xclip` in `neovim.nix`. Still
  load-bearing for a *different* bug (nix dev shells shadowing glibc) — keep it.
