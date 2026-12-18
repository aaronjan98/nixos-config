{
  description = "AJ's NixOS configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # Pinned separately from nixpkgs-unstable so bumping vesktop doesn't drag
    # zotero's bundled firefox-esr forward onto an EOL/insecure build.
    nixpkgs-vesktop.url = "github:NixOS/nixpkgs/5d2b81a7a3be3e2f832879028e4d60abbf58e9a0";
    # Pinned separately (not tracking nixpkgs-unstable) so updating HA for a
    # CVE never drags ctranslate2/zotero/etc. forward onto whatever happens
    # to be broken in unstable that week.
    nixpkgs-home-assistant.url = "github:NixOS/nixpkgs/1e69be93f90631933f1b6cb823bc985c152d2575";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-tools.url = "path:./tools";

    nix-flatpak.url = "github:gmodena/nix-flatpak";

    nixos-hardware.url = "github:NixOS/nixos-hardware";
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, nixpkgs-vesktop, nixpkgs-home-assistant, sops-nix, nix-tools, nix-flatpak, nixos-hardware, ... }:
    let
      system = "x86_64-linux";

      allowUnfreePredicate = pkg:
        builtins.elem (nixpkgs.lib.getName pkg) [
          "open-webui"
	  "cursor"
	  "claude-code"
        ];

      localOverlay = (final: prev: {
        antigravity-cli = final.callPackage ./pkgs/antigravity-cli/default.nix { };
        breeze-hacked-cursor = final.callPackage ./pkgs/breeze-hacked-cursor/default.nix { };
        ctranslate2 = prev.ctranslate2.overrideAttrs (old: {
          src = final.fetchFromGitHub {
            owner = "OpenNMT";
            repo = "CTranslate2";
            tag = "v${old.version}";
            fetchSubmodules = true;
            hash = "sha256-cchwv+esysn/0v6RqD5zp306HfzOjjlCxH5usLETXs0=";
          };
        });
        llmfit = final.callPackage ./pkgs/llmfit/default.nix { };
        models = final.callPackage ./pkgs/models/default.nix { };
        openai-codex = final.callPackage ./pkgs/openai-codex/default.nix { };
        pi = final.callPackage ./pkgs/pi/default.nix { };
      });

      pkgsUnstable = import nixpkgs-unstable {
        inherit system;
        config = {
          inherit allowUnfreePredicate;
        };
        overlays = [ localOverlay ];
      };

      pkgsVesktop = import nixpkgs-vesktop { inherit system; };

      pkgsHomeAssistant = import nixpkgs-home-assistant { inherit system; };

      myOverlay = (final: prev:
        (localOverlay final prev) // {
          open-webui = pkgsUnstable.open-webui;
          llmfit = pkgsUnstable.llmfit;
          models = pkgsUnstable.models;
          code-cursor = pkgsUnstable.code-cursor;
          claude-code = pkgsUnstable.claude-code;
          opencode = pkgsUnstable.opencode;
          zotero = pkgsUnstable.zotero;
          emacs-pgtk = pkgsUnstable.emacs-pgtk;
          # Bumped past stable's 0.2.1 (crash in the Process/SplitParser stdout
          # reader under heavy Bluetooth-discovery churn); 0.3.0 is far steadier.
          quickshell = pkgsUnstable.quickshell;
          # Stable's 1.6.5 has broken Vencord patches against Discord's
          # current web client (blank white UI on launch); pin to a separate,
          # more recent nixpkgs rev for just this package - see nixpkgs-vesktop above.
          vesktop = pkgsVesktop.vesktop;
          # Stable's home-assistant (2025.11.3) predates the orjson CVE fix
          # shipped in upstream 2026.12.2; pull HA from its own pinned rev
          # (see nixpkgs-home-assistant above) rather than nixpkgs-unstable.
          home-assistant = pkgsHomeAssistant.home-assistant;
        });
    in
    {
      nixosConfigurations.thinkpad-t14 = nixpkgs.lib.nixosSystem {
        inherit system;

        specialArgs = { inherit nix-tools pkgsUnstable; snippetsDir = ./snippets; };

        modules = [
          ({ ... }: { nixpkgs.overlays = [ myOverlay ]; })

          ./hosts/thinkpad-t14/configuration.nix
          sops-nix.nixosModules.sops
          nix-flatpak.nixosModules.nix-flatpak
        ];
      };

      nixosConfigurations.framework-13 = nixpkgs.lib.nixosSystem {
        inherit system;

        specialArgs = { inherit nix-tools pkgsUnstable; snippetsDir = ./snippets; };

        modules = [
          ({ ... }: { nixpkgs.overlays = [ myOverlay ]; })

          ./hosts/framework-13/configuration.nix
          sops-nix.nixosModules.sops
          nix-flatpak.nixosModules.nix-flatpak
          nixos-hardware.nixosModules.framework-13-7040-amd
        ];
      };

      packages.x86_64-linux =
        let
          pkgsWithOverlay = import nixpkgs {
            inherit system;
            overlays = [ myOverlay ];
          };
        in { };
    };
}
