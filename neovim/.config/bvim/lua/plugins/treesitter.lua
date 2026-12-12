-- nvim-treesitter's `main` branch (what LazyVim pins) dropped `auto_install`,
-- so a filetype whose parser is not in `ensure_installed` simply has no parser
-- at all. Anything built on treesitter then fails on that buffer -- treesj is
-- the loudest about it ("Treesitter parser not found for current buffer"),
-- but highlighting, indent and folds are silently off too.
--
-- `ensure_installed` is in LazyVim's `opts_extend`, so this list is appended to
-- LazyVim's defaults rather than replacing them. Add a language here when you
-- start editing it; the parser is built on the next start of bvim.
return {
	{
		"nvim-treesitter/nvim-treesitter",
		opts = {
			ensure_installed = {
				"nix", -- the home-manager / NixOS configs in this repo
				"rust",
				-- `toml` (Cargo.toml) is already in LazyVim's defaults.
			},
		},
	},
}
