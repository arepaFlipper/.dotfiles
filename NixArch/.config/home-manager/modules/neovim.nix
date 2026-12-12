{ config, pkgs, unstable, nixvim, ... }:
let
  unstable = import <nixos-unstable> { config = { allowUnfree = true; }; };
in
{
  # No bare `neovim-unwrapped` here: `programs.neovim` below already puts an
  # `nvim` on PATH (the wrapper around that same derivation), so listing it
  # again only created a second bin/nvim competing for the profile link. The
  # wrapper won, which is why this module's options govern the editor you
  # actually run -- but relying on which side of a collision wins is not a
  # configuration. Change the editor via `programs.neovim`, not here.
  #
  # Note this differs from MacOS/.config/nix/modules/neovim.nix, which really
  # does install the plain package and skips `programs.neovim` entirely.
  home.packages = with pkgs; [
    gcc
    gnumake
    xclip # clipboard provider for bvim (see xdg.configFile below)
  ];

  programs.neovim = {
    enable = true;
    package = pkgs.neovim-unwrapped;
    defaultEditor = true;

    # Adopting home-manager's new (26.05) defaults explicitly, rather than
    # riding the legacy `true` that home.stateVersion = "25.05" still grants us
    # -- that legacy path is what emits the withRuby/withPython3 eval warnings.
    #
    # `false` is correct here, not merely quieter: nothing in bvim touches
    # either provider. There is no `python3_host_prog`/`ruby_host_prog`, no
    # `vim.g.loaded_*_provider`, and no plugin in lazy-lock.json that needs
    # them. They were only ever pulling a ruby gem env (the wrapper exported
    # GEM_HOME) and pynvim into the profile for nothing.
    #
    # If a future plugin does want python3, flip this back rather than
    # installing pynvim by hand -- the wrapper is what sets the host prog.
    withRuby = false;
    withPython3 = false;

    # Tools Neovim shells out to, put on its PATH. Not plugins -- lazy.nvim
    # owns those, so `pkgs.vimPlugins.*` here did nothing but add a store path
    # full of Lua to $PATH.
    #
    # nvim-treesitter's `main` branch builds every parser with the tree-sitter
    # CLI (`tree-sitter generate` + `tree-sitter build`) and a C compiler; with
    # neither on PATH, `:TSInstall` fails and treesitter is quietly dead for
    # any filetype outside the prebuilt set. Mason happens to have a copy of
    # the CLI on this machine, which is exactly the out-of-band state this
    # module exists to avoid.
    extraPackages = [
      pkgs.gcc
      pkgs.tree-sitter
      pkgs.nodejs # some grammars generate from a JS grammar.js
    ];

    # rust-analyzer needs the std library *sources* to know what `Vec`,
    # `Option`, etc. are -- without them hover (`K`) on any std item is empty
    # and its log says "can't load standard library, try installing `rust-src`".
    # The toolchain here is pacman's `rust`, whose sysroot (/usr) ships no
    # sources (Arch splits them into `rust-src`). Point rust-analyzer at
    # nixpkgs' copy instead. Set on the nvim wrapper, so it reaches the
    # rust-analyzer that Neovim spawns without needing a re-login, and
    # --set-default so an explicit RUST_SRC_PATH in the shell still wins.
    #
    # Caveat: these are nixpkgs' std sources, which can trail pacman's rustc by
    # a release. Fine for hover/goto/completion; if you ever see std APIs that
    # are newer than this, install pacman's `rust-src` and drop this line.
    extraWrapperArgs = [
      "--set-default" "RUST_SRC_PATH" "${pkgs.rustPlatform.rustLibSrc}"
    ];
  };

  # OS-specific clipboard config, sourced by bvim's lua/config/options.lua.
  # NixArch: without this, no clipboard tool is installed, so Neovim falls back
  # to auto-detection and picks the tmux provider (because $TMUX is set) —
  # which only reaches tmux's paste buffer, not the X clipboard.
  #
  # `env -u LD_LIBRARY_PATH` is load-bearing. Nix dev shells (e.g. the qmk one)
  # prepend their own lib dirs to LD_LIBRARY_PATH, and those override a Nix
  # binary's RPATH. A shell carrying systemd-261.2 (built against glibc-2.42)
  # makes anything from the pinned glibc-2.40 nixpkgs die with
  # "GLIBC_ABI_GNU2_TLS not found" — same class of bug as ghostty, qutebrowser
  # and polybar on this machine. Clearing it lets xclip use its own RPATH.
  #
  # The DISPLAY block below is equally load-bearing. tmoxpen is often run from an
  # SSH login (`ssh golf` from juliett, then `tmoxpen pico`), so the tmux *server*
  # inherits an environment with no DISPLAY and no XAUTHORITY. tmux then applies
  # update-environment on attach, which does not just skip those variables — it
  # records them as explicitly unset, so `tmux show-environment -t <session>`
  # prints `-DISPLAY` / `-XAUTHORITY` and every pane in that session starts
  # without them. xclip there dies with "Can't open display: (null)", and Neovim
  # swallows the provider's failure, so a yank silently never leaves the buffer.
  # Attaching later from a local ghostty does not repair it: the session env is
  # only re-read when a pane is created, never for the nvim already running.
  #
  # So resolve the display from the X socket instead of trusting the environment.
  xdg.configFile."bvim-local/clipboard.lua".text = ''
    if (vim.env.DISPLAY or "") == "" then
      local socket = vim.fn.glob("/tmp/.X11-unix/X*", false, true)[1]
      if socket then
        vim.env.DISPLAY = ":" .. socket:match("X(%d+)$")
      end
    end
    if (vim.env.XAUTHORITY or "") == "" then
      local xauth = vim.fn.expand("~/.Xauthority")
      if vim.uv.fs_stat(xauth) then
        vim.env.XAUTHORITY = xauth
      end
    end

    -- xclip and OSC 52 run together, because the two reach different clipboards:
    --
    --   xclip  -> this machine's X clipboard. Synergy's clipboardSharing picks it
    --             up and carries it to the other screens on the next cursor
    --             switch, so it only arrives once you move the cursor.
    --   OSC 52 -> the clipboard of the terminal emulator actually in front of
    --             you, immediately, even when that is a ghostty on another host
    --             reached over ssh.
    --
    -- The OSC 52 half REQUIRES `set -g set-clipboard on` in tmux; it is set in
    -- modules/tmux.nix, do not drop it. tmux's default `external` lets tmux emit
    -- OSC 52 for its own copy-mode buffers but silently discards OSC 52 written
    -- by an application -- so under `external` this whole branch is dead code and
    -- only xclip runs. (An earlier version of this comment claimed `external`
    -- relays it. It does not; verified against the live server with an OSC 52
    -- probe, which produced no tmux buffer under `external` and one under `on`.)
    --
    -- A yank fires both. Paste prefers xclip: it is local and instant, whereas
    -- OSC 52 paste has to query the terminal, blocks up to a second when nothing
    -- answers, and makes ghostty prompt (clipboard-read defaults to `ask`). So
    -- the OSC 52 read is only a fallback for when there is no X display at all.
    local osc52 = require("vim.ui.clipboard.osc52")

    -- `env -u LD_LIBRARY_PATH` is load-bearing, see the Nix comment above.
    local function xclip(selection, ...)
      return { "env", "-u", "LD_LIBRARY_PATH", "xclip", "-selection", selection, ... }
    end

    local function has_display()
      return (vim.env.DISPLAY or "") ~= ""
    end

    local function copy(reg, selection)
      local to_terminal = osc52.copy(reg)
      return function(lines, regtype)
        -- Isolated, so neither path can stop the other from running.
        pcall(to_terminal, lines, regtype)
        if not has_display() then
          return
        end
        -- Deliberately not :wait()ed. xclip forks to keep owning the selection
        -- and leaves stdout open in the child, so waiting on it can hang.
        pcall(vim.system, xclip(selection), {
          stdin = table.concat(lines, "\n"),
          text = true,
        }, function(res)
          -- A silently failing xclip is what made this bug so hard to see.
          if res.code ~= 0 then
            vim.schedule(function()
              vim.notify(
                "clipboard: xclip exited " .. res.code .. " " .. (res.stderr or ""),
                vim.log.levels.WARN
              )
            end)
          end
        end)
      end
    end

    local function paste(reg, selection)
      local from_terminal = osc52.paste(reg)
      return function()
        if has_display() then
          -- `xclip -o` reads and exits, so waiting on this one is safe.
          local ok, res = pcall(function()
            return vim.system(xclip(selection, "-o"), { text = true }):wait(2000)
          end)
          if ok and res.code == 0 then
            -- Keeping the trailing empty line matches what the command-based
            -- provider returns (systemlist with keepempty), which is how
            -- Neovim recovers the linewise regtype from its own cache.
            return vim.split(res.stdout, "\n")
          end
        end
        return from_terminal()
      end
    end

    vim.g.clipboard = {
      name = "xclip+osc52",
      copy = {
        ["+"] = copy("+", "clipboard"),
        ["*"] = copy("*", "primary"),
      },
      paste = {
        ["+"] = paste("+", "clipboard"),
        ["*"] = paste("*", "primary"),
      },
      cache_enabled = 0,
    }
    vim.opt.clipboard = "unnamedplus"
  '';

  # OS-specific plugin overrides, sourced by bvim's lua/config/lazy.lua.
  # NixArch: use the gruvbox colorscheme instead of LazyVim's tokyonight default.
  xdg.configFile."bvim-local/plugins.lua".text = ''
    return {
      { "ellisonleao/gruvbox.nvim", priority = 1000, lazy = false, opts = {} },
      { "LazyVim/LazyVim", opts = { colorscheme = "gruvbox" } },
    }
  '';

  home.sessionVariables = {
    LUA_PATH = "${pkgs.luarocks-nix}/share/lua/5.1/?.lua;;";
    LUA_CPATH = "${pkgs.luarocks-nix}/lib/lua/5.1/?.so;;";
  };

  home.activation = {
    init = ''
      #luarocks install --local neovim
    '';
  };

}

