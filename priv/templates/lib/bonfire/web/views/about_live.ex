defmodule Bonfire.Web.Views.AboutLive do
  @moduledoc "The About page: the community's introduction, moderators, rules, links and defaults; on the guest board for guests."
  use Bonfire.UI.Common.Web, :surface_live_view

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def mount(_params, _session, socket) do
    is_guest? = is_nil(current_user_id(socket))

    {:ok,
     socket
     |> assign(
       page: "about",
       selected_tab: :about,
       is_guest?: is_guest?,
       page_title: l("About "),
       # the moderators are on the page
       sidebar_widgets: [
         guests: [secondary: []],
         users: [secondary: [{Bonfire.Tag.Web.WidgetTagsLive, []}]]
       ]
     )
     |> assign(Bonfire.UI.Common.GuestBoardLive.layout_assigns(is_guest?))
     # members get no page header either, except on phones, for its menu button
     |> assign(no_header: if(is_guest?, do: true, else: :desktop))}
  end
end
