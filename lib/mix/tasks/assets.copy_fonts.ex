defmodule Mix.Tasks.Assets.CopyFonts do
  @moduledoc """
  Copies KaTeX font files from `assets/node_modules/katex/dist/fonts` into
  `priv/static/assets/css/fonts` so `@font-face` rules in `app.css` resolve locally.
  """
  use Mix.Task

  @shortdoc "Copies KaTeX fonts into priv/static/assets/css/fonts"

  @impl Mix.Task
  def run(_args) do
    src = Path.join(["assets", "node_modules", "katex", "dist", "fonts"])
    dest = Path.join(["priv", "static", "assets", "css", "fonts"])

    if File.dir?(src) do
      File.mkdir_p!(dest)
      File.cp_r!(src, dest)
    else
      Mix.raise(
        "KaTeX fonts directory not found at #{src}. Run `npm install --prefix assets` first."
      )
    end
  end
end
