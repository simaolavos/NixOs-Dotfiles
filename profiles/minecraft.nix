{ inputs, config, pkgs, lib, ... }:
let
  # ── Players ────────────────────────────────────────────────
  # To add someone: put their exact in-game name here and rebuild.
  # (Names are case-sensitive.)
  players = [
    "GalinhaTurquesa"
  ];

  # Offline-mode UUID, same as Java's UUID.nameUUIDFromBytes("OfflinePlayer:<name>").
  offlineUUID = name:
    let
      h = builtins.hashString "md5" "OfflinePlayer:${name}";
      c = i: builtins.substring i 1 h;
      variant = { "0"="8"; "1"="9"; "2"="a"; "3"="b"; "4"="8"; "5"="9"; "6"="a"; "7"="b";
                  "8"="8"; "9"="9"; "a"="a"; "b"="b"; "c"="8"; "d"="9"; "e"="a"; "f"="b"; };
      s = a: b: builtins.substring a b h;
    in "${s 0 8}-${s 8 4}-3${s 13 3}-${variant.${c 16}}${s 17 3}-${s 20 12}";
in
{
  imports = [ inputs.nix-minecraft.nixosModules.minecraft-servers ];
  nixpkgs.overlays = [ inputs.nix-minecraft.overlay ];

  services.minecraft-servers = {
    enable = true;
    eula = true;
    openFirewall = true; # 25565/tcp — router forwards it to 192.168.1.88

    servers.main = {
      enable = true;
      # Don't start on boot. Start/stop by hand:
      #   sudo systemctl start minecraft-server-main
      #   sudo systemctl stop  minecraft-server-main
      autoStart = false;

      # 26.x needs Java 25; nix-minecraft still defaults to 21 for this one.
      package = pkgs.fabricServers.fabric-26_3.override { jre_headless = pkgs.jdk25_headless; };
      jvmOpts = "-Xms1G -Xmx3G";

      whitelist = lib.genAttrs players offlineUUID;

      serverProperties = {
        motd = "zeno";
        max-players = 3;
        server-port = 25565;
        difficulty = "normal";
        gamemode = "survival";
        # Off so friends with non-premium clients can join.
        # EasyAuth makes everyone /register and /login with a password,
        # so nobody can join using someone else's name.
        online-mode = false;
        enforce-secure-profile = false; # required by EasyAuth for offline players
        white-list = true;
        enforce-whitelist = true;
      };

      symlinks.mods = pkgs.linkFarmFromDrvs "mods" [
        (pkgs.fetchurl {
          url = "https://cdn.modrinth.com/data/P7dR8mSH/versions/lPHkrIVF/fabric-api-0.167.0%2B26.3.jar";
          sha512 = "c01532a9a46ae90f83fb57de265e884bbb46106a844e6d9db21d08d1713f360e0a987255d5d965697465fe3910798af6c5dcf64ed3d34e85064ca41b7bff3d20";
        })
        (pkgs.fetchurl {
          url = "https://cdn.modrinth.com/data/aZj58GfX/versions/tg9zq3cP/easyauth-mc26.3-3.5.2.jar";
          sha512 = "3aab89fea548ad83fbb0703ac6824a90053a8bfc6adbf431287a69ea1110c1f1bf309d019c8fbc6d2ab1dbd9034d3b570b3c0879fbd0b5bf9575c215131cc5a6";
        })
        # FerriteCore — lower RAM usage (server-side only)
        (pkgs.fetchurl {
          url = "https://cdn.modrinth.com/data/uXXizFIs/versions/d5ddUdiB/ferritecore-9.0.0-fabric.jar";
          sha512 = "d81fa97e11784c19d42f89c2f433831d007603dd7193cee45fa177e4a6a9c52b384b198586e04a0f7f63cd996fed713322578bde9a8db57e1188854ae5cbe584";
        })
        # Chunky — pre-generate chunks: mc cmd chunky radius 2000; mc cmd chunky start
        (pkgs.fetchurl {
          url = "https://cdn.modrinth.com/data/fALzjamp/versions/86FKD9qx/Chunky-Fabric-1.5.66.jar";
          sha512 = "6f0323daa69d61bd3b3fbe9d8b713664d9b7c69182183f8dcff6362b43783639778a96e32215dbfd329588f06b60a5d93656dbb1d391c660db203482aa972d5e";
        })
      ];
    };
  };

  # `mc` helper: mc start|stop|restart|status|console|logs|cmd <command>|players
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "mc";
      runtimeInputs = with pkgs; [ tmux systemd coreutils gnugrep ];
      text = ''
        unit=minecraft-server-main
        sock=/run/minecraft/main.sock
        dir=${config.services.minecraft-servers.dataDir}/main
        sudo=""; [ "$(id -u)" -eq 0 ] || sudo=sudo

        send() { $sudo tmux -S "$sock" send-keys "$*" Enter; }
        running() { systemctl is-active --quiet "$unit"; }

        case "''${1:-help}" in
          start)   $sudo systemctl start "$unit" && echo "Minecraft a arrancar… (mc logs para ver)";;
          stop)    $sudo systemctl stop "$unit" && echo "Minecraft desligado.";;
          restart) $sudo systemctl restart "$unit" && echo "Minecraft a reiniciar…";;
          status)  systemctl status "$unit" --no-pager -n 0;;
          console)
            running || { echo "O servidor está desligado (mc start)."; exit 1; }
            echo "Para sair sem desligar: Ctrl+b e depois d"; sleep 1
            $sudo tmux -S "$sock" attach;;
          logs)    journalctl -u "$unit" -f -n 50 --no-pager;;
          cmd)
            shift
            [ $# -gt 0 ] || { echo "uso: mc cmd <comando>   ex: mc cmd op GalinhaTurquesa"; exit 1; }
            running || { echo "O servidor está desligado."; exit 1; }
            send "$*"; sleep 1
            journalctl -u "$unit" -n 3 --no-pager -o cat;;
          reset)
            # Wipe the world (all dimensions), start fresh, pre-generate with Chunky.
            radius="''${2:-2000}"
            case "$radius" in *[!0-9]*|"") echo "Raio inválido: $radius"; exit 1;; esac
            echo "Isto APAGA o mundo (overworld, nether e end) para sempre e gera um novo."
            echo "Depois pré-gera um raio de $radius blocos à volta do spawn."
            read -rp "Escreve 'apagar' para confirmar: " ans
            [ "$ans" = apagar ] || { echo "Cancelado."; exit 1; }

            $sudo systemctl stop "$unit"
            $sudo rm -rf "$dir/world" "$dir/config/chunky/tasks"
            since="$(date '+%Y-%m-%d %H:%M:%S')"
            $sudo systemctl start "$unit"

            echo "A gerar o mundo novo…"
            ready() { journalctl -u "$unit" --since "$since" -o cat --no-pager | grep 'Done (' >/dev/null; }
            for _ in $(seq 300); do
              ready && break
              running || { echo "O servidor foi abaixo. Vê: mc logs"; exit 1; }
              sleep 1
            done
            ready || { echo "O servidor não arrancou em 5 min. Vê: mc logs"; exit 1; }

            send "chunky spawn"; sleep 1
            send "chunky radius $radius"; sleep 1
            send "chunky start"; sleep 2
            journalctl -u "$unit" -n 4 --no-pager -o cat
            echo "Pré-geração a correr. Progresso: mc logs  |  pausar: mc cmd chunky pause";;
          players)
            running || { echo "O servidor está desligado."; exit 1; }
            send list; sleep 1
            journalctl -u "$unit" -n 5 --no-pager -o cat | grep -i "players online" || true;;
          *)
            cat <<USAGE
        uso: mc <comando>
          start      liga o servidor
          stop       desliga o servidor
          restart    reinicia o servidor
          status     mostra se está ligado
          console    abre a consola (sair: Ctrl+b, d)
          logs       segue os logs ao vivo (sair: Ctrl+c)
          players    quem está online
          cmd <...>  manda um comando, ex: mc cmd op GalinhaTurquesa
          reset [r]  APAGA o mundo, cria um novo e pré-gera raio r (padrão 2000)
        USAGE
            ;;
        esac
      '';
    })
  ];
}
