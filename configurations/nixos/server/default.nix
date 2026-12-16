{ lib, pkgs, ... }:

let
    enableIwara = true;
in {
    imports = [
        ./hardware-configuration.nix
        ./disko-config.nix
        ../../../modules
        ./copyparty.nix
    ];

    moduleLoadout = {
        terminal = {
            shell = "zsh";
            multiplexer = "tmux";
            editor = "nvf";
            fileBrowser = "yazi";
        };

        programs = {
            git.enable = true;
            password-store.enable = true;
            opencode.enable = true;
        };

        services = {
            ssh.enable = true;
            udiskie.enable = true;
        };
    };

    home-manager.users.craft.home.packages = with pkgs; [
        copyparty
    ];

    services.openssh.settings.X11Forwarding = true;
    # Supervise the existing private checkout and its durable local database.
    # The checkout's flake.lock owns Node/PostgreSQL/browser versions.
    systemd.services = let
        root = "/home/craft/iwara-gpt-6";
        develop = "${pkgs.nix}/bin/nix develop ${root} --command";
        common = {
            User = "craft";
            WorkingDirectory = root;
            UMask = "0077";
            TimeoutStartSec = 600;
            TimeoutStopSec = 180;
        };
        environment = {
            HOME = "/home/craft";
            ENV_FILE = "${root}/.env";
        };
    in {
        zfs-mount.enable = false;
    } // lib.optionalAttrs enableIwara {
        iwara-db = {
            description = "Afterlight local PostgreSQL";
            wantedBy = [ "multi-user.target" ];
            unitConfig.RequiresMountsFor = root;
            inherit environment;
            serviceConfig = common // {
                Type = "forking";
                PIDFile = "${root}/.local/postgres/postmaster.pid";
                ExecStartPre = "${develop} pnpm db:init";
                ExecStart = "${develop} pnpm db:start";
                ExecStop = "${develop} pnpm db:stop";
                Restart = "on-failure";
                RestartSec = 10;
            };
        };
        iwara-web = {
            description = "Afterlight private web app (loopback and Tailscale 5173)";
            wantedBy = [ "multi-user.target" ];
            requires = [ "iwara-db.service" ];
            wants = [ "network-online.target" "tailscaled.service" ];
            after = [ "iwara-db.service" "network-online.target" "tailscaled.service" ];
            inherit environment;
            serviceConfig = common // {
                Type = "exec";
                ExecStart = "${develop} pnpm dev";
                Restart = "always";
                RestartSec = 10;
            };
        };
        iwara-worker = {
            description = "Afterlight durable ingestion and recommendation worker";
            wantedBy = [ "multi-user.target" ];
            requires = [ "iwara-db.service" ];
            wants = [ "network-online.target" ];
            after = [ "iwara-db.service" "network-online.target" ];
            environment = environment // { WORKER_ENABLED = "true"; };
            serviceConfig = common // {
                Type = "exec";
                ExecStart = "${develop} node --import tsx apps/worker/src/main.ts";
                KillMode = "mixed";
                Restart = "always";
                RestartSec = 10;
            };
        };
    };
    environment.systemPackages = [ pkgs.xorg.xauth ];

    networking.hostId = "a0235cef";

    boot.supportedFilesystems = [ "zfs" ];

    services.zfs = {
        autoScrub.enable = true;
        trim.enable = true;
    };

      boot.loader.efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot-efi/disk1";
    };

    boot.loader.grub = {
        enable = true;
        zfsSupport = true;
        efiSupport = true;

        # no BIOS MBR install, only EFI
        devices = [ "nodev" ];
        copyKernels = true;

        # mirror EFI contents to all four ESPs
        mirroredBoots = [
            { path = "/boot-efi/disk1"; devices = [ "nodev" ]; }
            { path = "/boot-efi/disk2"; devices = [ "nodev" ]; }
            { path = "/boot-efi/disk3"; devices = [ "nodev" ]; }
            { path = "/boot-efi/disk4"; devices = [ "nodev" ]; }
        ];
    };

    system.stateVersion = "25.05";
    home-manager.users.craft.home.stateVersion = "25.05";
}
