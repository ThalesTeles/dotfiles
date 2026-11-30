-- Autocompletar (blink.cmp) só em arquivos de código.
-- Em texto (markdown, txt, gitcommit etc.) ele fica desligado.
local texto = { markdown = true, text = true, gitcommit = true, tex = true, plaintex = true, typst = true, [""] = true }

return {
  "saghen/blink.cmp",
  opts = {
    enabled = function()
      return not texto[vim.bo.filetype] and vim.bo.buftype ~= "prompt"
    end,
  },
}
