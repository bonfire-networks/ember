defmodule Bonfire.Web.Components.AboutContentLive do
  @moduledoc "Community information shared by the guest and signed-in About pages."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Render as a sheet on the guest board (guests) rather than a column in the signed-in layout."
  prop sheet, :boolean, default: false

  @doc "About's widgets: the moderators, the rules and the community links."
  def widgets, do: Bonfire.UI.Common.Widgets.by_ids([:mods, :community_rules, :community_links])
end
