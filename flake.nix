{
    description = "Should be a System Flake";

    outputs = { self, nixpkgs, home-manager, nix-on-droid, ... } @inputs:
        let
            # lib = nixpkgs.lib.extend (final: prev: (import ./lib final) // home-manager.lib);

            androidProot = import ./lib/android-proot.nix;
            nixosConfigurationNames = (builtins.attrNames (builtins.readDir ./configurations/nixos));
            nixOnDroidConfigurationNames = (builtins.attrNames (builtins.readDir ./configurations/nix-on-droid));
            manualConfigurations = [ "uconsole" ];
        in {
            homeManagerModules.default = { ... }: {
                imports = [
                    inputs.nvf.homeModules.nvf
                    inputs.sops-nix.homeManagerModules.sops
                    inputs.zen-browser.homeModules.beta
                    inputs.lan-mouse.homeManagerModules.default
                ];
            };

            nixosConfigurations = nixpkgs.lib.genAttrs (nixpkgs.lib.subtractLists manualConfigurations nixosConfigurationNames) (name: nixpkgs.lib.nixosSystem {
                specialArgs = {
                    inherit inputs androidProot;
                    configurationName = name;
                    buildScope = "nixos";
                };

                modules = [
                    self.nixosModules.default
                    (./configurations/nixos + "/${name}")
                ];
            }) // {
                "uconsole" = inputs.nixos-raspberrypi.lib.nixosSystem {
                    trustCaches = false;

                    specialArgs = {
                        inherit inputs androidProot;
                        configurationName = "uconsole";
                        buildScope = "nixos";
                    };

                    modules = [
                        self.nixosModules.default
                        (./configurations/nixos + "/uconsole")
                    ];
                };
            };

            # homeConfigurations = nixpkgs.lib.genAttrs (builtins.attrNames (builtins.readDir ./configurations/home)) (name: home-manager.lib.homeManagerConfiguration {
            #     extraSpecialArgs = {
            #         inherit inputs lib androidProot;
            #         configurationName = name;
            #         buildScope = "home";
            #     };
            #
            #     modules = [ (./configurations/home + "/${name}") ];
            # });

            nixOnDroidConfigurations = nixpkgs.lib.genAttrs nixOnDroidConfigurationNames (name: nix-on-droid.lib.nixOnDroidConfiguration {
                pkgs = import inputs.nixpkgs {
                    system = "aarch64-linux";
                    config = { allowUnfree = true; };
                    overlays = [ androidProot.androidIntegrationFetchFromGitHubOverlay ];
                };

                extraSpecialArgs = {
                    inherit inputs androidProot;
                    configurationName = name;
                    buildScope = "nix-on-droid";
                };

                modules = [
                    (./configurations/nix-on-droid + "/${name}")
                    inputs.stylix.nixOnDroidModules.stylix
                    ({ ... }: {
                        home-manager.extraSpecialArgs = {
                            inherit inputs androidProot;
                            configurationName = name;
                            buildScope = "nix-on-droid";
                        };

                        home-manager.config.imports = [
                            self.homeManagerModules.default
                        ];
                    })
                ];

                home-manager-path = home-manager.outPath;
            });

            nixosModules.default = { ... }: {
                imports = [
                    inputs.home-manager.nixosModules.home-manager
                    inputs.sops-nix.nixosModules.sops
                    inputs.disko.nixosModules.disko
                    inputs.stylix.nixosModules.stylix
                    ./modules
                ];

                home-manager.users.craft.imports = [
                    self.homeManagerModules.default
                ];
            };
        };

    inputs = {
        nixpkgs.url = "github:nixos/nixpkgs";

        nixos-hardware.url = "github:nixos/nixos-hardware";

        codex-cli-nix = {
            url = "github:sadjow/codex-cli-nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        home-manager = {
            url = "github:nix-community/home-manager";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        disko = {
            url = "github:nix-community/disko/latest";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        nix-on-droid = {
            url = "github:nix-community/nix-on-droid";
            inputs.nixpkgs.follows = "nixpkgs";
            inputs.home-manager.follows = "home-manager";
        };

        sops-nix = {
            url = "github:mic92/sops-nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        # For uconsole
        nixos-raspberrypi = {
            url = "github:robertjakub/nixos-raspberrypi/develop";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        oom-hardware = {
            url = "github:robertjakub/oom-hardware/devel";
            inputs.nixpkgs.follows = "nixpkgs";
            inputs.nixos-raspberrypi.follows = "nixos-raspberrypi";
        };

        stylix.url = "github:danth/stylix";

        hyprland.url = "github:hyprwm/Hyprland";

        uconsole-hyprland = {
            url = "github:hyprwm/Hyprland/v0.45.2";
            inputs.aquamarine.url = "github:hyprwm/aquamarine/v0.4.4";
        };

        iio-hyprland.url = "github:JeanSchoeller/iio-hyprland";

        hyprgrass = {
            url = "github:horriblename/hyprgrass";
            inputs.hyprland.follows = "hyprland";
        };

        nvf = {
            url = "github:NotAShelf/nvf";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        zen-browser.url = "github:0xc000022070/zen-browser-flake";

        lobster = {
            url = "github:justchokingaround/lobster";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        lan-mouse.url = "github:feschber/lan-mouse";

        llm-agents.url = "github:numtide/llm-agents.nix";

        opencode.url = "github:anomalyco/opencode/v1.18.3";

        copyparty.url = "github:9001/copyparty";

        hytale-launcher.url = "github:JPyke3/hytale-launcher-nix";

        nix-minecraft.url = "github:Infinidoge/nix-minecraft";
    };
}
