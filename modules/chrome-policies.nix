# Managed Chrome policy for this household's own hosts.
#
# Google Chrome reads /etc/opt/chrome/policies/managed/*.json — the path is
# compiled into the binary, so this applies however Chrome itself was installed
# (here it comes from a profile, not from systemPackages). Declaring it means
# both laptops get it from a rebuild instead of someone setting a flag per
# machine and losing it on the next profile reset.
{ ... }:

{
  environment.etc."opt/chrome/policies/managed/janoworks.json".text = builtins.toJSON {
    # Lets dictation and voice mode work on http://ai.home.
    #
    # getUserMedia is gated on a *secure context*. On a plain-HTTP origin Chrome
    # does not prompt and then deny — it never exposes the microphone at all,
    # which surfaces in Open WebUI as "Permission denied when accessing
    # microphone". No Open WebUI setting and no Chrome site permission can
    # change that; the API is simply absent.
    #
    # The transport genuinely is encrypted — ai.home is reached over the tailnet
    # or the LAN, and sweetpea-to-framework-13 is already inside WireGuard — but
    # the browser has no way to know that, because "secure context" is a
    # property of the URL scheme, not of the network. This policy is how you
    # tell it, and it is the designed mechanism rather than a workaround.
    #
    # Scoped to this one origin on purpose. A broader pattern (a bare hostname,
    # or a wildcard) would also mark anything else answering that name as
    # trustworthy, and would hand the microphone and clipboard to it.
    OverrideSecurityRestrictionsOnInsecureOrigin = [ "http://ai.home" ];
  };
}
