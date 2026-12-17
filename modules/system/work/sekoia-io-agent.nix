{
  inputs,
  pkgs,
  ...
}: {
  services.sekoia-agent = {
    enable = true;
    intakeKeyFile = "/var/src/secrets/sekoia-agent-intake-key";
    package = inputs.sekoia-nixpkgs.packages.${pkgs.stdenv.hostPlatform.system}.sekoia-agent.overrideAttrs (finalAttrs: old: {
      version = "1.13.0";
      # shortcut: upstream pins a stale agent-latest; remove when its checksum is fixed.
      src = pkgs.fetchurl {
        url = "https://app.sekoia.io/api/v1/xdr-agent/download/agent-latest";
        hash = "sha256-sJXipWaDq3c46jLjRCPUMti5HshMvMTDFHwiAhbdzP8=";
      };
      doInstallCheck = true;
      installCheckPhase = ''
        runHook preInstallCheck
        grep -aFq 'SEKOIA.IO/agent/config.AgentVersion=v${finalAttrs.version}+' "$out/agent"
        runHook postInstallCheck
      '';
    });
    settings = {
      roles = [
        "event-collector"
      ];
    };
  };
}
