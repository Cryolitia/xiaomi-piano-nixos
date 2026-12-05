_final: previous:
{
  gnomeExtensions = previous.gnomeExtensions // {
    freon = previous.gnomeExtensions.freon.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./freon-pause-display-polling.patch ];
    });
  };
}
