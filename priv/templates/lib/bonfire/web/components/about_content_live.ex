defmodule Bonfire.Web.Components.AboutContentLive do
  @moduledoc "Community information shared by the guest and signed-in About pages."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Render as a sheet on the guest board (guests) rather than a column in the signed-in layout."
  prop sheet, :boolean, default: false

  @doc "About's widgets: the moderators, the rules and the community links."
  def widgets, do: Bonfire.UI.Common.Widgets.by_ids([:mods, :community_rules, :community_links])

  @doc "Whether the About page shows the instance's defaults for members (its digital space); on unless the instance turned it off."
  def show_defaults?,
    do:
      Config.declare_and_get(
        [
          category: :identity,
          name: l("Show the instance defaults on the About page"),
          description: l("The defaults members start with, listed at the end of the About page."),
          scopes: [:instance],
          type: :boolean
        ],
        [Bonfire.Web.Views.AboutLive, :include, :preferences],
        true
      ) != false
end
