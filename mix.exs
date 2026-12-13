defmodule TypebReader.MixProject do
  use Mix.Project

  @source_url "https://github.com/felixsastre/typeb-reader-ex"

  def project do
    [
      app: :typeb_reader,
      version: "0.1.0",
      elixir: "~> 1.20",
      deps: deps(),
      source_url: @source_url
    ]
  end

  defp deps do
    [
      {:cucumber, "~> 1.3", only: :test},
      {:stream_data, "~> 1.4", only: :test}
    ]
  end
end
