{pkgs, ...}: {
  home.packages = [
    pkgs.openbao # bao
    pkgs.opentofu # tofu
    pkgs.pinniped
    (pkgs.azure-cli.withExtensions (with pkgs.azure-cli.extensions; [
      vm-repair
    ]))
  ];
}
