{ config, pkgs, ... }:
let
  inherit (config.system) build;
  inherit (config.system.image) id version;
in
{
  system.build.imageUpdate =
    pkgs.runCommand "${id}-update-${version}"
      {
        __structuredAttrs = true;
        # the uki's command line would pull in the whole system
        unsafeDiscardReferences.out = true;
        nativeBuildInputs = [ pkgs.buildPackages.zstd ];
      }
      ''
        mkdir $out
        # the store partitions, which are split out of the full image
        zstd -T$NIX_BUILD_CORES --output-dir-flat $out ${build.image}/*.store*.raw
        cp ${build.uki}/*.efi $out
        cd $out
        sha256sum -- * > SHA256SUMS
      '';
}
