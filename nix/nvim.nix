# share/nvim: every plugin by name under plugins/, and the tree-sitter parsers
# WITH their queries under site/. lazy.nvim's dev mechanism resolves every spec
# inside plugins/; nothing is ever fetched. The config is a plain dotfile
# (inside/dotfiles/.config/nvim) and names /opt/twentyy/current only.
{ lib, vimPlugins, runCommand }:
let
  # The name lazy.nvim derives from the repo URL, or the spec's own name.
  plugins = with vimPlugins; {
    "LazyVim" = LazyVim;
    "lazy.nvim" = lazy-nvim;
    "snacks.nvim" = snacks-nvim;
    "blink.cmp" = blink-cmp;
    "blink.compat" = blink-compat;
    "friendly-snippets" = friendly-snippets;
    "bufferline.nvim" = bufferline-nvim;
    "lualine.nvim" = lualine-nvim;
    "noice.nvim" = noice-nvim;
    "nui.nvim" = nui-nvim;
    "mini.icons" = mini-icons;
    "mini.ai" = mini-ai;
    "mini.pairs" = mini-pairs;
    "mini.surround" = mini-surround;
    "which-key.nvim" = which-key-nvim;
    "gitsigns.nvim" = gitsigns-nvim;
    "trouble.nvim" = trouble-nvim;
    "todo-comments.nvim" = todo-comments-nvim;
    "flash.nvim" = flash-nvim;
    "grug-far.nvim" = grug-far-nvim;
    "persistence.nvim" = persistence-nvim;
    "plenary.nvim" = plenary-nvim;
    "conform.nvim" = conform-nvim;
    "nvim-lint" = nvim-lint;
    "nvim-lspconfig" = nvim-lspconfig;
    "lazydev.nvim" = lazydev-nvim;
    "nvim-treesitter" = nvim-treesitter;
    "nvim-treesitter-textobjects" = nvim-treesitter-textobjects;
    "nvim-ts-autotag" = nvim-ts-autotag;
    "ts-comments.nvim" = ts-comments-nvim;
    "tokyonight.nvim" = tokyonight-nvim;
    "catppuccin" = catppuccin-nvim;
    "SchemaStore.nvim" = SchemaStore-nvim;
    "venv-selector.nvim" = venv-selector-nvim;
    "nvim-dap" = nvim-dap;
    "nvim-dap-ui" = nvim-dap-ui;
    "nvim-dap-virtual-text" = nvim-dap-virtual-text;
    "nvim-dap-python" = nvim-dap-python;
    "nvim-nio" = nvim-nio;
    "render-markdown.nvim" = render-markdown-nvim;
  };

  # LazyVim's ensure_installed (core + the extras we enable) plus the
  # languages these repos are written in.
  grammars = [
    "bash" "c" "cpp" "css" "diff" "dockerfile" "dtd" "fish" "git_config" "gitcommit"
    "gitignore" "go" "html" "javascript" "jsdoc" "json" "json5" "lua" "luadoc"
    "luap" "make" "markdown" "markdown_inline" "ninja" "nix" "nu" "powershell"
    "printf" "python" "query" "regex" "rst" "sql" "toml" "tsx" "typescript"
    "vim" "vimdoc" "xml" "yaml"
  ];

  ts = vimPlugins.nvim-treesitter.withPlugins (p: map (n: p.${n}) grammars);
in
runCommand "twentyy-nvim" { passthru = { inherit grammars; }; } ''
  mkdir -p $out/plugins $out/site/parser $out/site/queries
  ${lib.concatStrings (
    lib.mapAttrsToList (n: p: "ln -s ${p} $out/plugins/${lib.escapeShellArg n}\n") plugins
  )}
  ${lib.concatMapStrings (dep: ''
    for f in ${dep}/parser/*.so; do
      [ -e "$f" ] && ln -sf "$f" "$out/site/parser/$(basename "$f")"
    done
    for q in ${dep}/queries/*; do
      [ -e "$q" ] && ln -sfn "$q" "$out/site/queries/$(basename "$q")"
    done
  '') ts.passthru.dependencies}

  # Query-only languages that others inherit from (ecma, jsx, html_tags, dtd):
  # without them javascript, tsx, html and xml queries are errors.
  while :; do
    added=
    for l in $(grep -rhoE '^;+ *inherits: *[a-z_,() ]+' $out/site/queries/*/ | sed 's/.*inherits: *//; s/[(),]/ /g'); do
      [ -e $out/site/queries/$l ] && continue
      ln -s ${vimPlugins.nvim-treesitter}/runtime/queries/$l $out/site/queries/$l
      [ -e $out/site/queries/$l/ ] || { echo "no queries for inherited $l"; exit 1; }
      added=1
    done
    [ -n "$added" ] || break
  done

  # A parser without its queries loads and highlights nothing (nu did).
  for g in ${toString grammars}; do
    [ -e $out/site/parser/$g.so ] || { echo "no parser: $g"; exit 1; }
    [ -e $out/site/queries/$g/highlights.scm ] || { echo "no highlights: $g"; exit 1; }
  done
''
