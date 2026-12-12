{ config, lib, ... }:

# Memory / background-load tuning for an 8 GB Mac.
#
# Two layers:
#  1. Preferences (system.defaults.*) — turn the features off in Settings terms.
#  2. launchctl disable — stop the per-user agents that keep running anyway.
#     `launchctl disable` persists across reboots (stored in
#     /private/var/db/com.apple.xpc.launchd/disabled.<uid>.plist) and works on
#     SIP-protected Apple agents; it does not modify /System.
#
# To undo one agent:  launchctl enable gui/$(id -u)/<label>   (then log out/in)
# To undo everything: remove it from `disabledAgents` below AND run the enable
#                     command above; removing from the list alone does not
#                     re-enable it.

let
  user = config.system.primaryUser;

  disabledAgents = [
    # --- Siri AI (macOS 27 "Siri AI.app", bundle id com.apple.campo) ---
    "com.apple.campo"
    "com.apple.CampoRemoteService"

    # --- Classic Siri (already "Assistant Enabled = 0", but agents still run) ---
    "com.apple.Siri.agent"
    "com.apple.assistantd"
    "com.apple.assistant_cdmd"
    "com.apple.siriactionsd"
    "com.apple.siriinferenced"
    "com.apple.siriknowledged"
    "com.apple.siriappintentsd"
    "com.apple.siri.context.service"
    "com.apple.sirittsd"
    "com.apple.SiriTTSTrainingAgent"

    # --- Apple Intelligence / generative features ---
    "com.apple.generativeexperiencesd"
    "com.apple.GenerativeFunctions.agentstored"
    "com.apple.intelligenceflowd"
    "com.apple.intelligencecontextd"
    "com.apple.visualintelligenced"

    # --- Photos / media ML indexing (heavy, runs in the background) ---
    # Side effect: Photos "People"/memories and search-by-content stop updating.
    "com.apple.photoanalysisd"
    "com.apple.mediaanalysisd"
  ];

  home = "/Users/christopher";

  # Spotlight Privacy list (System Settings > Spotlight > Search Privacy).
  # Code repos and package caches: lots of churn, no value in Spotlight.
  # Additive only: removing a path here does not un-exclude it; use the
  # Settings pane for that. ~/sync_repo/brain (Obsidian vault) stays indexed.
  spotlightExclusions = map (p: "${home}/${p}") [
    "Documents/ABEXUS"
    "Documents/abacus"
    "Documents/compensar"
    "Documents/yt-tutos"
    "tmp"
    ".dotfiles"
    ".npm"
    ".cache"
    ".cargo"
    ".rustup"
    ".bun"
    ".config/yarn"
  ];
in
{
  system.defaults = {
    NSGlobalDomain = {
      # Snappier windows; less animation work for WindowServer.
      NSAutomaticWindowAnimationsEnabled = false;
      NSWindowResizeTime = 0.001;
    };

    dock = {
      show-recents = false;
      mineffect = "scale";
      launchanim = false;
      expose-animation-duration = 0.1;
      # Don't reorder Spaces by recent use (plays nicer with AeroSpace).
      mru-spaces = false;
    };

    CustomUserPreferences = {
      # Siri / Siri AI
      "com.apple.assistant.support" = {
        "Assistant Enabled" = false;
        "Siri Data Sharing Opt-In Status" = 2; # 2 = opted out
        "Search Queries Data Sharing Status" = 2;
      };
      "com.apple.Siri" = {
        StatusMenuVisible = false;
        VoiceTriggerUserEnabled = false; # "Hey Siri" / "Siri"
        TypeToSiriEnabled = false;
        SiriPrefStashedStatusMenuVisible = false;
      };

      # Siri Suggestions / Spotlight suggestions phoning home.
      "com.apple.suggestions" = {
        SuggestionsAppLibraryEnabled = false;
      };
      "com.apple.lookup.shared" = {
        LookupSuggestionsDisabled = true;
      };

      # No .DS_Store on network / removable volumes.
      "com.apple.desktopservices" = {
        DSDontWriteNetworkStores = true;
        DSDontWriteUSBStores = true;
      };

      # Don't relaunch every app that was open at logout.
      "com.apple.loginwindow" = {
        TALLogoutSavesState = false;
      };

      # No ad tracking / personalized ads.
      "com.apple.AdLib" = {
        allowApplePersonalizedAdvertising = false;
      };
    };
  };

  # Runs as root during `darwin-rebuild switch`.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "performance: disabling Siri / AI background agents for ${user}..." >&2
    uid=$(id -u ${lib.escapeShellArg user})
    # Must run inside the user's launchd context: as plain root, `disable` on
    # gui/<uid> returns 0 but is silently not persisted on macOS 27.
    # `bootout` is refused for SIP-protected agents; they stop at next login.
    asuser() { launchctl asuser "$uid" sudo -u ${lib.escapeShellArg user} "$@"; }
    for label in ${lib.escapeShellArgs disabledAgents}; do
      asuser launchctl disable "gui/$uid/$label" || true
      asuser launchctl bootout "gui/$uid/$label" 2>/dev/null || true
    done
    count=$(launchctl print-disabled "gui/$uid" | grep -c '=> disabled' || true)
    echo "performance: $count agents disabled for gui/$uid (takes effect at next login)" >&2

    # Needs Full Disk Access for the terminal that runs darwin-rebuild.
    vc=/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist
    pb=/usr/libexec/PlistBuddy
    if [ -r "$vc" ]; then
      echo "performance: updating Spotlight exclusions..." >&2
      "$pb" -c "Print :Exclusions" "$vc" >/dev/null 2>&1 \
        || "$pb" -c "Add :Exclusions array" "$vc"
      current=$("$pb" -c "Print :Exclusions" "$vc" | sed 's/^ *//')
      changed=0
      for p in ${lib.escapeShellArgs spotlightExclusions}; do
        [ -e "$p" ] || continue
        if ! printf '%s\n' "$current" | grep -Fxq "$p"; then
          "$pb" -c "Add :Exclusions: string $p" "$vc" && changed=1
        fi
      done
      if [ "$changed" = 1 ]; then
        launchctl kickstart -k system/com.apple.metadata.mds 2>/dev/null || killall mds 2>/dev/null || true
      fi
    else
      echo "performance: can't read $vc; grant your terminal Full Disk Access to manage Spotlight exclusions" >&2
    fi
  '';
}
