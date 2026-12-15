defmodule Mix.Tasks.Notebooks.Build do
  @moduledoc """
  Builds downloadable Jupyter notebooks (`.ipynb`) for every Code Lab exercise in
  English and Spanish into `priv/static/notebooks/` by invoking
  `scripts/build_notebooks.py`.
  """
  use Mix.Task

  @shortdoc "Builds Code Lab Jupyter notebooks into priv/static/notebooks/"

  @impl Mix.Task
  def run(args) do
    script = Path.expand("scripts/build_notebooks.py")

    if not File.exists?(script) do
      Mix.raise("Notebook build script not found at #{script}.")
    end

    {output, status} = run_python_script(script, args)

    if status == 0 do
      Mix.shell().info(String.trim(output))
    else
      Mix.raise("scripts/build_notebooks.py failed (exit #{status}):\n#{output}")
    end
  end

  defp run_python_script(script, args) do
    case System.find_executable("python3") || System.find_executable("python") ||
           System.find_executable("py") do
      exe when is_binary(exe) ->
        System.cmd(exe, [script | args], stderr_to_stdout: true)

      nil ->
        # Windows App Execution Aliases (e.g. Microsoft Store Python under WindowsApps)
        # are reparse points that Erlang's :os.find_executable/1 skips; invoke via cmd /c.
        if match?({:win32, _}, :os.type()) do
          System.cmd("cmd", ["/c", "python", script | args], stderr_to_stdout: true)
        else
          Mix.raise(
            "Python executable (`python3` or `python`) not found in PATH; required to run scripts/build_notebooks.py."
          )
        end
    end
  end
end
