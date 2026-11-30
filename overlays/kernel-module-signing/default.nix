{ ... }:
# The kmod aggregator (since nixpkgs PR #571181) expects a per-module
# kmodigest certificate (<module>.ko.cer) next to every external module.
#
# - virtualbox: backport of NixOS/nixpkgs#594659 (fixes NixOS/nixpkgs#593243).
#   nixpkgs PR #588287 renamed linuxPackages.virtualbox's `virtualbox`
#   argument to `virtualboxHardened`, but nixos/modules/virtualisation/
#   virtualbox-host.nix still calls
#   `kernelPackages.virtualbox.override { inherit virtualbox; }`, so systems
#   with virtualbox.host enabled fail evaluation with "called with unexpected
#   argument 'virtualbox'". Accept the old argument name and forward it until
#   the pinned nixpkgs includes the upstream fix.
#
#   (This also used to backport NixOS/nixpkgs@7bd4fa646a08, "linuxPackages.virtualbox:
#   enable module signing during install", because the bundled
#   Makefile-footer.gmk cleared CONFIG_MODULE_SIG* during modules_install.
#   The pinned nixpkgs now includes that commit, so the tweak was dropped.)
#
# - framework-laptop-kmod: its custom installPhase bypasses modules_install,
#   so the module is never signed and no certificate is emitted (build fails
#   with "cat: extra/framework_laptop.ko.cer: No such file or directory").
#   Route it through the standard modules_install flow instead. The module's
#   Makefile routes all targets through kbuild, so `make modules_install`
#   works as-is.
(
  final: prev:
  let
    enableModuleSigning =
      linuxPackages:
      linuxPackages.extend (
        self: super: {
          virtualbox = prev.lib.makeOverridable (
            args@{
              virtualbox ? prev.virtualboxHardened,
              ...
            }:
            super.virtualbox.override (
              builtins.removeAttrs args [ "virtualbox" ] // { virtualboxHardened = virtualbox; }
            )
          ) { };

          framework-laptop-kmod = super.framework-laptop-kmod.overrideAttrs (oldAttrs: {
            makeFlags = (oldAttrs.makeFlags or [ ]) ++ [ "INSTALL_MOD_PATH=$(out)" ];
            installTargets = [ "modules_install" ];
            # Drop the custom installPhase (it only copied the unsigned .ko)
            # so the default install phase runs `make modules_install`, which
            # signs the module and emits framework_laptop.ko.cer alongside it.
            installPhase = null;
          });
        }
      );
  in
  {
    linuxPackages = enableModuleSigning prev.linuxPackages;
    linuxPackages_latest = enableModuleSigning prev.linuxPackages_latest;
  }
)
