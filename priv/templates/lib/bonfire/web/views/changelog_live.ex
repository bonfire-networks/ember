defmodule Bonfire.Web.Views.ChangelogLive do
  @moduledoc """
  The main instance home page, mainly for guests visiting the instance
  """
  use Bonfire.UI.Common.Web, :surface_live_view

  # without the licence comment at the top of the file: text that starts with `<` is taken for HTML, so its markdown would be shown unconverted
  @changelog (with {:ok, text} <-
                     File.read("#{Config.get(:project_path, "../..")}/docs/CHANGELOG.md") do
                {:ok, String.replace(text, ~r/\A\s*<!--.*?-->\s*/s, "")}
              end)

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def mount(_params, _session, socket) do
    # app = String.capitalize(Bonfire.Application.name_and_flavour())
    # instance_name = Config.get([:ui, :theme, :instance_name], app)

    links =
      Config.get([:ui, :theme, :instance_welcome, :links], %{
        l("About Bonfire") => "https://bonfirenetworks.org/",
        l("Contribute") => "https://bonfirenetworks.org/contribute/"
      })

    changelog =
      case @changelog do
        {:ok, changelog} -> changelog
        _ -> nil
      end

    {:ok,
     socket
     |> assign(
       page: "Changelog",
       page_title: l("Changelog"),
       links: links,
       
       changelog: changelog,
       without_sidebar: false
     )}
  end
end
