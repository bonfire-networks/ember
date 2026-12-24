defmodule Bonfire.Web.Components.AboutContentLive do
  @moduledoc "Community information shared by the guest and signed-in About pages."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Render as a sheet on the guest board (guests) rather than a column in the signed-in layout."
  prop sheet, :boolean, default: false

  @doc "The page's main widgets, from `Bonfire.UI.Common.Widgets.for_place/2`."
  prop widgets, :list, default: []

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
