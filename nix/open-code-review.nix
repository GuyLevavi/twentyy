# alibaba/open-code-review -- an LLM code reviewer over local git diffs.
# Experimental: on trial against the in-house model.
#
# Upstream's static release binary, from npm's per-platform package.
{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "open-code-review";
  version = "1.13.3";

  src = fetchurl {
    url = "https://registry.npmjs.org/@alibaba-group/ocr-linux-x64/-/ocr-linux-x64-${finalAttrs.version}.tgz";
    hash = "sha256-XdrrxeG0WwwefbtPxvlDQMXTjc5gm6x+dn5uM5GPrQA=";
  };

  nativeBuildInputs = [ makeWrapper ];

  # Point it at the same vLLM endpoint pi uses, unless OCR_LLM_* say
  # otherwise. Unconfigured it defaults to the Anthropic protocol and fails
  # with "no valid LLM endpoint configured". vLLM ignores the token when it
  # runs without --api-key, but ocr refuses an empty one.
  # Telemetry is already off unless OCR_ENABLE_TELEMETRY=1.
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  installPhase = ''
    install -Dm755 bin/opencodereview $out/bin/opencodereview
    wrapProgram $out/bin/opencodereview \
      --run 'export OCR_LLM_URL="''${OCR_LLM_URL:-''${AIRGAP_LLM_BASE_URL:-}}"' \
      --run 'export OCR_LLM_TOKEN="''${OCR_LLM_TOKEN:-''${AIRGAP_LLM_API_KEY:-none}}"' \
      --run 'export OCR_LLM_MODEL="''${OCR_LLM_MODEL:-''${AIRGAP_LLM_MODEL_ID:-}}"' \
      --set-default OCR_LLM_PROTOCOL openai
    ln -s opencodereview $out/bin/ocr
  '';

  meta = {
    description = "AI code review CLI over local git changes";
    homepage = "https://github.com/alibaba/open-code-review";
    license = lib.licenses.asl20;
    mainProgram = "ocr";
  };
})
