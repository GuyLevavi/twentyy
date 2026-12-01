# The release tar. Complete: every path of the closure, never a delta. Nothing
# in it needs Nix. `current` is the last member, so an interrupted untar never
# leaves it pointing at half a release.
{
  runCommand,
  closureInfo,
  gnutar,
  zstd,
  pigz,
  release,
  version,
}:
let
  closure = closureInfo { rootPaths = [ release ]; };
in
runCommand "twentyy-${version}.tar.gz"
  {
    nativeBuildInputs = [ gnutar pigz ];
    passthru = { inherit closure; };
  }
  ''
    r=root/opt/twentyy/releases/${version}
    mkdir -p $r
    cp -a ${release}/. $r/
    chmod -R u+w $r
    cp ${closure}/store-paths $r/store-paths
    chmod -R u+rwX,go+rX root
    ln -s releases/${version} root/opt/twentyy/current
    # The entrypoint writes session.env here as an arbitrary uid with gid 0.
    mkdir root/opt/twentyy/etc
    chmod 775 root/opt/twentyy/etc

    # --hard-dereference: an optimised store hard-links equal files (symlinks
    # too), which would make the tar depend on the build host.
    t="tar --hard-dereference --owner=0 --group=0 --sort=name --mtime=@1 --format=gnu"
    sed 's|^/||' ${closure}/store-paths > paths.txt
    $t -C / -cf out.tar -T paths.txt
    $t --mode=g=u -C root -rf out.tar opt/twentyy/releases opt/twentyy/etc
    $t -C root -rf out.tar opt/twentyy/current
    pigz -n -6 -p ''${NIX_BUILD_CORES:-4} < out.tar > $out
  ''
