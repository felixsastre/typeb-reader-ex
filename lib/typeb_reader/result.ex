defmodule TypebReader.Result do
  @moduledoc false

  # Applies fun to every item and keeps the results in order, stopping at the first error.
  def traverse([], _fun), do: {:ok, []}

  def traverse([item | rest], fun) do
    with {:ok, result} <- fun.(item),
         {:ok, results} <- traverse(rest, fun) do
      {:ok, [result | results]}
    end
  end
end
