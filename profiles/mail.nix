{ config, inputs, lib, ... }:
let
  fqdn = "mx.sslavos.com";
  webmail = "webmail.sslavos.com";
  relay = "[mail.smtp2go.com]:587";
in
{
  imports = [ inputs.simple-nixos-mailserver.nixosModules.default ];

  age.secrets.mail-password-hash.file = ../secrets/mail-password-hash.age;
  age.secrets.mail-spam-password-hash.file = ../secrets/mail-spam-password-hash.age;

  # One line: [mail.smtp2go.com]:587 <smtp user>:<smtp password>
  age.secrets.mail-relay-sasl = {
    file = ../secrets/mail-relay-sasl.age;
    owner = config.services.postfix.user;
  };

  mailserver = {
    enable = true;
    stateVersion = 5;
    inherit fqdn;
    domains = [ "sslavos.com" ];

    # Certificate issued through the nginx vhost below.
    x509.useACMEHost = fqdn;

    # AdGuard already owns port 53.
    localDnsResolver = false;

    accounts."me@sslavos.com" = {
      hashedPasswordFile = config.age.secrets.mail-password-hash.path;
      aliases = [ "postmaster@sslavos.com" "simaolavos@sslavos.com" "announcements@sslavos.com" ];
    };

    accounts."spam@sslavos.com" = {
      hashedPasswordFile = config.age.secrets.mail-spam-password-hash.path;
      aliases = [];
    };
  };

  # The home IP is residential, so outgoing mail goes through SMTP2GO.
  services.postfix.settings.main = {
    relayhost = [ relay ];
    smtp_sasl_auth_enable = true;
    smtp_sasl_password_maps = "texthash:${config.age.secrets.mail-relay-sasl.path}";
    smtp_sasl_security_options = "noanonymous";
    # Keeps postfix from picking CRAM-MD5 when a relay offers it.
    smtp_sasl_mechanism_filter = "plain, login";
    smtp_tls_security_level = lib.mkForce "encrypt";
    # tarnished (Tailscale) sends IST Notifier's emails as announcements@ without a login.
    mynetworks = [ "127.0.0.0/8" "[::1]/128" "100.103.157.49/32" ];
  };

  # Local to rspamd as well, so tarnished's mail is DKIM-signed and not greylisted.
  services.rspamd.locals."options.inc".text = ''
    local_addrs = [ "127.0.0.0/8", "::1/128", "100.103.157.49/32" ];
  '';
  # Its host-name checks count a Tailscale address with no reverse DNS as spam.
  services.rspamd.locals."settings.conf".text = ''
    tarnished {
      priority = high;
      ip = "100.103.157.49";
      apply {
        groups_disabled = ["hfilter"];
        symbols_disabled = ["RDNS_NONE", "AUTH_NA"];
      }
    }
  '';

  # Served directly from the home IP (DNS-only A record), like photos.
  services.roundcube = {
    enable = true;
    hostName = webmail;
    extraConfig = ''
      $config['imap_host'] = "ssl://${fqdn}";
      $config['smtp_host'] = "ssl://${fqdn}";
      $config['smtp_user'] = "%u";
      $config['smtp_pass'] = "%p";
      $config['username_domain'] = "sslavos.com";
      $config['product_name'] = "sslavos mail";
    '';
  };

  # Roundcube reaches the mail server locally instead of via the router.
  networking.hosts."127.0.0.1" = [ fqdn ];

  # Only here to issue the mail server certificate.
  services.nginx.virtualHosts.${fqdn} = {
    enableACME = true;
    forceSSL = true;
    locations."/".return = "301 https://${webmail}$request_uri";
  };

  services.cloudflare-dyndns.domains = [ fqdn webmail ];

  security.acme.acceptTerms = true;

  networking.firewall.allowedTCPPorts = [ 80 443 ];
}
