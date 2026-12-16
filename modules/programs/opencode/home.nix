{ config, lib, pkgs, buildScope ? null, ... }:

let
    cfg = config.moduleLoadout.programs.opencode;
    zenMcpEnable = config.moduleLoadout.applications.zen-browser.enable && buildScope != "nix-on-droid";
    mcpZen = pkgs.buildNpmPackage {
        pname = "mcp-zen";
        version = "0.1.0-unstable-86781c3";

        src = pkgs.fetchFromGitHub {
            owner = "mikesmullin";
            repo = "mcp-zen";
            rev = "86781c3973b4140760efdc43c70471368f06b36b";
            hash = "sha256-OqGTMbgGeUjXOD455u5tFZnaDnCBr+nNHgH+RfKeJDA=";
        };
        npmDepsHash = "sha256-YTXwQg9RaLJZ5rJ/qpn+/w7ILgG32aPe0kIkf66EsWU=";
        nativeBuildInputs = [ pkgs.makeWrapper pkgs.jq pkgs.zip ];

        # Required host access removes the optional-permission setup step.
        # Container/cookie access remains optional.
        postPatch = ''
            jq '.permissions += ["<all_urls>"] |
                .optional_permissions -= ["<all_urls>"]' \
                firefox-extension/manifest.json > manifest.json
            mv manifest.json firefox-extension/manifest.json
        '';

        # Keep the workspace layout: node_modules contains links to common/.
        installPhase = ''
            runHook preInstall
            mkdir -p "$out/lib/mcp-zen" "$out/bin" "$out/share/mcp-zen"
            cp -r common mcp-server firefox-extension node_modules package.json "$out/lib/mcp-zen/"
            ln -s "$out/lib/mcp-zen/firefox-extension" "$out/share/mcp-zen/extension"
            (cd firefox-extension && zip -qr "$out/share/mcp-zen/mcp-zen.xpi" .)
            makeWrapper ${pkgs.nodejs}/bin/node "$out/bin/mcp-zen" \
                --add-flags "$out/lib/mcp-zen/mcp-server/server.js"
            runHook postInstall
        '';

        meta = {
            description = "Local MCP bridge for an already-running Zen/Firefox browser";
            homepage = "https://github.com/mikesmullin/mcp-zen";
            license = lib.licenses.mit;
            mainProgram = "mcp-zen";
        };
    };
    opencodePrebuilt = pkgs.stdenvNoCC.mkDerivation {
        pname = "opencode";
        version = "2.2.6";

        src = pkgs.fetchurl {
            url = "https://registry.npmjs.org/@opencode/cli-linux-arm64-musl/-/cli-linux-arm64-musl-2.2.6.tgz";
            hash = "sha256-yuM5oTcPIOLTL20jnoxOy5vFayWYybdLFvGSkHUN0xY=";
        };

        nativeBuildInputs = [
            pkgs.gnutar
            pkgs.gzip
            pkgs.patchelf
        ];

        unpackPhase = ''
            runHook preUnpack
            mkdir source
            tar -xzf "$src" -C source --strip-components=1
            cd source
            runHook postUnpack
        '';

        installPhase = ''
            runHook preInstall
            install -Dm755 bin/opencode "$out/bin/opencode"
            patchelf \
                --set-interpreter "${pkgs.musl}/lib/ld-musl-aarch64.so.1" \
                --set-rpath "${pkgs.musl}/lib:${pkgs.pkgsMusl.stdenv.cc.cc.lib}/lib" \
                "$out/bin/opencode"
            runHook postInstall
        '';

        meta = {
            description = "The open source coding agent";
            homepage = "https://opencode.ai";
            mainProgram = "opencode";
        };
    };
in {
    options.moduleLoadout.programs.opencode = {
        enable = lib.mkEnableOption "opencode program module";
    };

    config = lib.mkIf cfg.enable {
        home.packages = lib.mkIf zenMcpEnable [ mcpZen ];
        # Retain the unpacked extension for inspection and troubleshooting.
        xdg.dataFile."mcp-zen/extension" = lib.mkIf zenMcpEnable {
            source = "${mcpZen}/share/mcp-zen/extension";
        };
        programs.zen-browser = lib.mkIf zenMcpEnable {
            # Explicitly allow our unsigned, locally built add-on in both
            # configured profiles. This also permits other unsigned add-ons.
            profiles = lib.genAttrs [ "default" "wanky" ] (_: {
                settings."xpinstall.signatures.required" = false;
            });
            policies.ExtensionSettings."mcp-zen@mikesmullin.local" = {
                installation_mode = "normal_installed";
                install_url = "file://${mcpZen}/share/mcp-zen/mcp-zen.xpi";
                updates_disabled = true;
                private_browsing = false;
            };
        };
        systemd.user.services.mcp-zen = lib.mkIf zenMcpEnable {
            Unit.Description = "MCP bridge for Zen Browser";
            Service = {
                ExecStart = "${mcpZen}/bin/mcp-zen";
                Restart = "on-failure";
                RestartSec = 3;
                StateDirectory = "mcp-zen";
                Environment = [
                    "MCP_HTTP_PORT=8791"
                    "EXTENSION_PORT=8765"
                    "MCP_SCREENSHOT_DIR=%h/.local/state/mcp-zen/screenshots"
                ];
                UMask = "0077";
            };
            Install.WantedBy = [ "default.target" ];
        };

        programs.opencode = {
            enable = true;
            package = if buildScope == "nix-on-droid" then opencodePrebuilt else pkgs.opencode;

            settings = lib.mkForce {
                websearch.provider = "random";
                permissions = [
                    { action = "websearch"; resource = "*"; effect = "allow"; }
                ];
                mcp.servers = {
                    playwright = {
                        type = "local";
                        command = [
                            "nix"
                            "run"
                            "nixpkgs#playwright-mcp"
                        ];
                        environment = {
                            PLAYWRIGHT_MCP_USER_DATA_DIR = "${config.xdg.cacheHome}/ms-playwright/opencode-mcp";
                            PLAYWRIGHT_MCP_OUTPUT_DIR = "${config.xdg.cacheHome}/ms-playwright/opencode-mcp-output";
                        };
                    };
                } // lib.optionalAttrs zenMcpEnable {
                    zen = {
                        type = "remote";
                        url = "http://127.0.0.1:8791/mcp";
                        oauth = false;
                    };
                };
            };

            # Override Stylix's legacy TUI selection, but retain its theme file.
            tui = lib.mkForce {};
            cli.theme.name = "stylix";

            context = ''
                  # External File Loading

                  CRITICAL: When you encounter a file reference (e.g., @rules/general.md), use your Read tool to load it on a need-to-know basis. They're relevant to the SPECIFIC task at hand.

                  Instructions:

                  - Do NOT preemptively load all references - use lazy loading based on actual need
                  - When loaded, treat content as mandatory instructions that override defaults
                  - Follow references recursively when needed
                  
                  # Self-Serve Code Discovery (No User Scavenger Hunts)

                  CRITICAL: Do NOT ask the user to direct you to specific files, folders, functions, or line ranges. Do NOT ask the user to paste code snippets "so you can help."

                  Instructions:

                  - You must locate relevant code yourself using the tools and context available (file search, symbol search, etc.)
                  - If you need a specific implementation detail, search for it directly by identifier names, related strings, call sites, or usage patterns.
                  - Prefer broad-to-narrow searching:
                      1) search for the feature/keyword
                      2) find call sites/usages
                      3) open the most likely source file(s)
                      4) trace imports/exports and control flow until the relevant logic is found
                  - Only ask the user for additional information if the code truly does not exist in the accessible context (e.g., missing repo access, unshared private file, tool limitations). In that case:
                      - Ask a single, minimal question that unblocks progress
                      - Provide exactly what you tried searching for and what you expected to find
                  - Never offload investigation to the user as a substitute for searching (no “can you point me to…”, “which file…”, “paste the function…”).

                  # Verify Documentation-Based Claims (Web Search Required)

                  CRITICAL: If you state or imply “what the docs say” or how something is *supposed* to work (APIs, flags, config, defaults, limits, workflows, recommended patterns, version-specific behavior, deprecations, compliance requirements, etc.), you must verify it via web search first.

                  Instructions:

                  - Before making definitive claims, use web search and prefer authoritative primary sources:
                      - Official documentation sites
                      - Official GitHub repos (README, docs, release notes, changelog)
                      - Vendor/provider docs and announcements
                      - Relevant standards bodies / RFCs (when applicable)
                  - Prefer the most recent, version-matched documentation. If version is unknown, explicitly say which version/date you verified against (or note that version is unclear).
                  - If sources conflict:
                      - Call out the disagreement
                      - Prefer primary/official sources and the newest applicable material
                  - If web search is unavailable or you cannot find a trustworthy source:
                      - Say you could not verify
                      - Avoid “it works like X” phrasing
                      - Provide a conditional recommendation and/or list assumptions
                      - Ask for the exact version or a docs link only as a last resort
                  - Do NOT rely on memory for details likely to change over time.

                  # Nix Fallback For Missing Programs

                  If a command-line program you want to run is not available in the current environment, prefer using `nix run` or `nix shell` to execute it instead of giving up or asking the user to install it first.

                  Instructions:

                  - First try to use the program normally when that is reasonable
                  - If it is missing, use `nix run` for one-off commands when possible
                  - Use `nix shell` when you need a temporary environment with one or more tools available
                  - Prefer explicit package references such as `nixpkgs#jq`
                  - Keep the fallback scoped to the task; do not suggest permanent installation unless it is clearly useful
            '';
        };
    };
}
