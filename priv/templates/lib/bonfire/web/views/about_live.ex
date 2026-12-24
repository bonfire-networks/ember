defmodule Bonfire.Web.Views.AboutLive do
  @moduledoc "The About page: the community's introduction, moderators, rules, links and defaults; on the guest board for guests."
  use Bonfire.UI.Common.Web, :surface_live_view

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  # declared so the saved order is found after a restart. No `scopes:`, as for the dashboard's
  Settings.declare_key([:ui, :widget_order, :about_main_widgets],
    category: :look_widgets,
    name: l("Order of the About page's main widgets"),
    type: :map
  )

  Settings.declare_key([:ui, :widget_order, :about_sidebar_widgets],
    category: :look_widgets,
    name: l("Order of the About page's sidebar widgets"),
    type: :map
  )

  def mount(_params, _session, socket) do
    current_user = current_user(socket)
    is_guest? = is_nil(current_user)

    {:ok,
     socket
     |> assign(
       page: "about",
       selected_tab: :about,
       is_guest?: is_guest?,
       page_title: l("About "),
       # the page's widgets, as the instance chose them (Widgets › About in instance settings), starting from the flavour's (`config :bonfire, Bonfire.Web.Views.AboutLive, widgets: [main: [...], sidebar: [...]]`)
       main_widgets: Bonfire.UI.Common.Widgets.for_place({__MODULE__, :main}, current_user),
       # guests have no sidebar
       sidebar_widgets:
         if(is_guest?,
           do: [],
           else: [
             users: [
               secondary:
                 Bonfire.UI.Common.Widgets.for_place({__MODULE__, :sidebar}, current_user)
             ],
             order_key: Bonfire.UI.Common.Widgets.order_key({__MODULE__, :sidebar})
           ]
         )
     )
     |> assign(Bonfire.UI.Common.GuestBoardLive.layout_assigns(is_guest?))
     # members get no page header either, except on phones, for its menu button
     |> assign(no_header: if(is_guest?, do: true, else: :desktop))}
  end
end
