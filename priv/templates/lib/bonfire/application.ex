defmodule Bonfire.Application do
  @moduledoc false
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications

  use Application
  require Cachex.Spec
  use Bonfire.Common.Config
  import Untangle

  @sup_name Bonfire.Supervisor
  @top_otp_app Config.get!(:otp_app)
  @env Application.compile_env!(@top_otp_app, :env)
  @endpoint_module Application.compile_env!(@top_otp_app, :endpoint_module)
  @repo_module Application.compile_env(@top_otp_app, :repo_module)

  @config (if Code.ensure_loaded?(Bonfire.Umbrella.MixProject) do
             Bonfire.Umbrella.MixProject.config()
           else
             Mix.Project.config()
           end)

  @project (if Code.ensure_loaded?(Bonfire.Umbrella.MixProject) do
              Bonfire.Umbrella.MixProject.project_info()
            end)

  def default_cache_hours, do: Config.get(:default_cache_hours) || 3

  def apps_before,
    do:
      [
        # Metrics
        Bonfire.Common.Telemetry.Metrics,
        # Vault that encrypts the secrets stored in the database
        Bonfire.Common.Vault,
        # Rate limiter
        rate_limiter(),
        # Database
        @repo_module,
        # Bonfire.Common.ReadOnlyRepo,
        # NOTE: behaviour modules are loaded prepared as part of `Config.LoadExtensionsConfig` in `runtime.exs` so no need to duplicate
        # Bonfire.Common.ExtensionBehaviour,
        # load instance Settings from DB into Config
        # a migration that fails at boot is logged as an error and sent to Sentry where configured, and boot carries on, rather than leaving the instance down
        if(@repo_module,
          do:
            {EctoSparkles.AutoMigrator,
             migration_error_callback_fn: fn version, desc, error, stacktrace ->
               Bonfire.Common.Errors.debug_exception(
                 "Migration #{version} (#{desc}) failed",
                 error,
                 stacktrace
               )
             end}
        ),
        # right after the migrator, so it sees the migrated database: disables the modules whose tables are missing (eg. after a failed migration), before anything is served
        if(@repo_module, do: Bonfire.Common.Repo.MissingTables),
        Needle.Tables,
        # the config/settings registry, built before the endpoint takes requests so no visit or `Settings.set` waits for its scan of every module, and so `LoadInstanceConfig` can write the declared keys' env defaults
        Bonfire.Common.ConfigSettingsRegistry,
        Bonfire.Common.Settings.LoadInstanceConfig,
        # one-shot startup tasks registered by any extension (e.g. recording per-instance ID cutoffs, one-off data rollouts), runs after LoadInstanceConfig so instance Settings are in Config, and off the boot-blocking path (see `Bonfire.Common.StartupTasks`)
        # moved to the end of `apps_after/1`: run here, they found the cache not started yet
        # Bonfire.Common.StartupTasks,
        # PubSub
        {Phoenix.PubSub, [name: Bonfire.Common.PubSub, adapter: Phoenix.PubSub.PG2]},
        Bonfire.UI.Common.Presence,
        # Page profiler storage (for LiveDashboard profiler page)
        Bonfire.UI.Common.PageTimingStorage,
        # Overload sampler: publishes the shared load level the shedding plugs read
        # (after PubSub, which its transition broadcasts use; ~free in :off mode)
        Bonfire.Common.Overload,
        # Log streaming lifecycle/filter (for LiveDashboard logs page)
        Bonfire.UI.Common.LogStreamManager,
        # Persistent Data Services
        # Bonfire.Data.AccessControl.Accesses,
        ## these populate on first call, so no need to run on startup:
        # Bonfire.Common.ContextModule,
        # Bonfire.Common.QueryModule,
        # Bonfire.Federate.ActivityPub.FederationModules
        # {PhoenixProfiler, name: Bonfire.Web.Profiler},
        {Finch, name: Bonfire.Finch, pools: finch_pool_config()},
        %{
          id: :bonfire_cache,
          start:
            {Cachex, :start_link,
             [
               :bonfire_cache,
               [
                 expiration: Cachex.Spec.expiration(default: :timer.hours(default_cache_hours())),
                 # increase for instances with more users (at least num. of users*2+1)
                 hooks: [
                   # Cachex.Spec.hook(module: Cachex.Stats),
                   Cachex.Spec.hook(
                     module: Cachex.Limit.Scheduled,
                     args: {
                       # setting cache max size
                       2_500,
                       # options for `Cachex.prune/3`
                       [],
                       # options for `Cachex.Limit.Scheduled`
                       []
                     }
                   )
                 ]
                 # NOTE: limit is deprecated in 4.0, replaced by hooks ^
                 #  limit:
                 #    Cachex.Spec.limit(
                 #      # max number of entries
                 #      size: 2_500,
                 #      # the policy to use for eviction
                 #      policy: Cachex.Policy.LRW,
                 #      # what % to reclaim when limit is reached
                 #      reclaim: 0.1
                 #    )
               ]
             ]}
        }
      ] ++
        Bonfire.Common.Utils.maybe_apply(Bonfire.Social.Graph, :maybe_applications, [],
          fallback_return: []
        )

  # Stuff that depends on the Endpoint and/or the above
  def apps_after(test_instance? \\ false),
    do:
      maybe_oban(test_instance?) ++
        maybe_telemetry_storage() ++
        maybe_desktop_webapp() ++
        # one-shot startup tasks (see `Bonfire.Common.StartupTasks`), last, so what they use is running: the cache, the instance Settings in Config (`LoadInstanceConfig`), Oban
        [Bonfire.Common.StartupTasks]

  # ++ [
  #   {Tz.UpdatePeriodically, [interval_in_days: 10]}
  # ] 

  def maybe_oban(test_instance? \\ false) do
    case Application.get_env(:bonfire, Oban, []) do
      [] ->
        []

      config ->
        [oban_child(config)] ++
          if test_instance? do
            test_config =
              config
              |> Keyword.put(:name, Oban.TestInstance)
              |> Keyword.put(:repo, Bonfire.Common.TestInstanceRepo)

            [oban_child(test_config)]
          else
            []
          end
    end
  end

  # Use a lazy start MFA (instead of `{Oban, config}`) so the Oban child computes its queue
  # limits from the instance throughput preset *at start time* — by then `LoadInstanceConfig`
  # (earlier in the tree) has loaded instance settings into Config. See `Bonfire.Common.ObanPresets`. (#1638)
  defp oban_child(config) do
    config
    |> Oban.child_spec()
    |> Map.put(:start, {Bonfire.Common.ObanPresets, :start_oban, [config]})
  end

  def project, do: @project
  def config, do: @config
  def name, do: Application.get_env(:bonfire, :app_name) || config()[:name] || "Bonfire"
  def flavour, do: Application.get_env(:bonfire, :flavour) || config()[:flavour] || ""

  @doc """
  The name of the distribution running on Bonfire: `APP_NAME` when the instance sets one, else the flavour's own name. Bonfire itself is always "Bonfire" where the software is identified (nodeinfo `software.name`), so a renamed instance still counts as Bonfire.
  """
  def flavour_name do
    configured_name = name()

    # the software's own name (from mix.exs) means APP_NAME was left at its default, so the flavour names itself
    if configured_name in [nil, "", :bonfire, "bonfire", "Bonfire", project()[:name]],
      do: flavour() |> String.replace("_", " ") |> String.trim(),
      else: configured_name
  end

  @doc """
  The version of the flavour's own dependency (from its `mix.exs`), for a distribution that versions its flavour separately from Bonfire and sets `config :bonfire, :flavour_overrides, version: true`. Otherwise nil, also when the flavour is not a loaded app.
  """
  def flavour_version do
    if Config.get([:flavour_overrides, :version], false) do
      with app when is_atom(app) <- Bonfire.Common.Types.maybe_to_atom(flavour()),
           vsn when not is_nil(vsn) <- Application.spec(app, :vsn) do
        to_string(vsn)
      else
        _ -> nil
      end
    end
  end

  def name_and_flavour,
    do:
      "#{name()} #{String.trim_leading(flavour(), "Bonfire")}"
      |> String.replace("_", " ")
      |> String.trim()

  def name_and_version, do: "#{name_and_flavour()} #{version()}"
  # the app env wins over the compiled version, so an image that is only re-tagged (not rebuilt) can still report the version it is released as
  def version, do: Application.get_env(:bonfire, :app_version) || config()[:version]
  def repository, do: project()[:sources_url] || project()[:source_url]

  # NOTE: bellow was moved to `Bonfire`

  def start(_type, _args) do
    Bonfire.Common.Telemetry.setup(@env, @repo_module)
    IO.puts("Logging and telemetry are set up...")

    # FIXME
    # :gen_event.swap_handler(
    #   :alarm_handler,
    #   {:alarm_handler, :swap},
    #   {Bonfire.Common.Telemetry.SystemMonitor, :ok}
    # )
    # |> IO.inspect(label: "SystemMonitor is set up")

    # Application.get_env(:bonfire, Bonfire.Web.Endpoint, [])
    # 

    applications(
      @env,
      System.get_env("TEST_INSTANCE") == "yes",
      Bonfire.Common.Extend.module_enabled?(Bonfire.API.GraphQL) and
        Bonfire.Common.Extend.module_enabled?(Bonfire.API.GraphQL.Schema),
      System.get_env("AS_DESKTOP_APP") in ["1", "true"]
    )
    |> Enum.reject(&is_nil/1)
    |> IO.inspect(label: "Application supervision tree")
    |> Supervisor.start_link(strategy: :one_for_one, name: @sup_name)
  end

  # include GraphQL API
  def applications(env, test_instance?, true = _with_graphql?, as_desktop) do
    IO.puts("Enabling the GraphQL API...")

    [
      # use persistent_term backend for Absinthe
      {Absinthe.Schema, Bonfire.API.GraphQL.Schema}
    ] ++
      applications(env, test_instance?, nil, as_desktop) ++
      [
        {Absinthe.Subscription, endpoint_module(as_desktop)}
      ]
  end

  def applications(_, true = _test_instance?, _any, as_desktop) do
    apps_before() ++
      [Bonfire.Common.TestInstanceRepo] ++
      [endpoint_module(as_desktop), Bonfire.Web.FakeRemoteEndpoint] ++
      maybe_pages_beacon() ++
      apps_after(true)
  end

  # def applications(:test, _, _any, _as_desktop) do
  #   applications(nil, nil, nil)
  # end

  def applications(env, _, _any, as_desktop) when env in [:dev, :test] do
    applications(nil, nil, nil, as_desktop) ++ [Bonfire.Common.Localise.POAnnotator]
  end

  @doc """
  In-memory history for LiveDashboard's metric charts, when switched on.

  Available in every env now, but `Bonfire.Common.Telemetry.Storage` defaults to disabled in prod,
  since the only thing that reads it is chart backfill. Not starting it at all when off means it
  costs nothing rather than nearly nothing.
  """
  def maybe_telemetry_storage do
    if Code.ensure_loaded?(CircularBuffer) and Bonfire.Common.Telemetry.Storage.enabled?() do
      [{Bonfire.Common.Telemetry.Storage, Bonfire.Common.Telemetry.Metrics.metrics()}]
    else
      []
    end
  end

  # running as desktop app
  def applications(_env, _, _any, true) do
    endpoint_module = endpoint_module(true)

    apps_before() ++
      [endpoint_module] ++
      maybe_pages_beacon() ++
      apps_after() ++
      [
        {Desktop.Window,
         [
           app: :bonfire,
           id: Bonfire,
           menubar: Bonfire.Desktop.MenuBar,
           icon_menu: Bonfire.Desktop.TaskMenu,
           title: "Bonfire",
           size: {900, 800},
           icon: "static/images/bonfire-icon.png",
           url: &endpoint_module.url/0
         ]}
      ]
  end

  # default apps
  def applications(_env, _, _any, _false) do
    apps_before() ++
      [endpoint_module(false)] ++
      maybe_pages_beacon() ++
      apps_after()
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  def config_change(changed, _new, removed) do
    endpoint_module().config_change(changed, removed)
    :ok
  end

  def endpoint_module(as_desktop \\ System.get_env("AS_DESKTOP_APP") in ["1", "true"])
  def endpoint_module(true), do: Bonfire.Desktop.Endpoint
  def endpoint_module(_false), do: @endpoint_module

  if Mix.target() == :app do
    defp maybe_desktop_webapp, do: [Bonfire.Desktop.WebApp]
  else
    defp maybe_desktop_webapp, do: []
  end

  def recompile do
    Phoenix.CodeReloader.reload(endpoint_module())
  end

  def recompile! do
    Application.stop(:bonfire)
    IEx.Helpers.recompile()
    Application.ensure_all_started(:bonfire)
  end

  def observer do
    Mix.ensure_application!(:wx)
    Mix.ensure_application!(:runtime_tools)
    Mix.ensure_application!(:observer)
    :observer.start()
  end

  # @doc "The system is restarted inside the running Erlang node, which means that the emulator is not restarted. All applications are taken down smoothly, all code is unloaded, and all ports are closed before the system is booted again in the same way as initially started."
  # def restart() do
  #   :init.restart()
  # end

  defp maybe_pages_beacon do
    if Bonfire.Common.Extend.module_enabled?(Beacon),
      do: [
        {Beacon,
         sites: [
           [
             site: :instance_site,
             endpoint: endpoint_module(),
             data_source: Bonfire.Pages.Beacon.DataSource
           ]
         ]}
      ],
      else: []
  end

  def finch_pool_config() do
    Config.get(:finch_pools, %{})
    |> maybe_add_sentry_pool()
  end

  def maybe_add_sentry_pool(pool_config) do
    case Bonfire.Common.Errors.maybe_sentry_dsn() do
      dsn when is_binary(dsn) ->
        Map.put(pool_config, dsn, size: 50)

      _ ->
        pool_config
    end
  end

  defp rate_limiter do
    # Read cleanup interval from config (default: 60 seconds)
    clean_period = 60_000

    {Bonfire.UI.Common.RateLimit, clean_period: clean_period}
  end
end
