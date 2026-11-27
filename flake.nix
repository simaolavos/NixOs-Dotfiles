{

  description = "My Nix configurations";

  inputs = {
    nixpkgs.url = "nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    simple-nixos-mailserver = {
      url = "gitlab:simple-nixos-mailserver/nixos-mailserver";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Only used by overlays/php-patch.nix for the PHP2Shell fix.
    nixpkgs-php.url = "github:nixos/nixpkgs/nixos-26.05";

    noctalia = {
      url = "github:noctalia-dev/noctalia-shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Fabric server + mods for profiles/minecraft.nix.
    nix-minecraft = {
      url = "github:Infinidoge/nix-minecraft";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    noctalia-qs = {
      url = "github:noctalia-dev/noctalia-qs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

  };

    outputs = { self, nixpkgs, ...}@inputs:
    let
      baseModules = [
        inputs.agenix.nixosModules.default
        inputs.home-manager.nixosModules.default
      ];
    in {
      nixosConfigurations = {
        rnl-simaolavos = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit inputs; };
          modules = baseModules ++ [./hosts/rnl-simaolavos/configuration.nix];
        };
        dog = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit inputs; };
          modules = baseModules ++ [./hosts/dog/configuration.nix ./profiles/noctalia.nix];
        };
        zeno = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit inputs; };
          modules = baseModules ++ [./hosts/zeno/configuration.nix];
        };

      };
    };
  }
