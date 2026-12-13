import Config

if config_env() == :test do
  config :cucumber,
    features: ["features/**/*.feature"],
    steps: ["features/step_definitions/**/*.exs"]
end
