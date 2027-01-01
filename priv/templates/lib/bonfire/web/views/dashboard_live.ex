defmodule Bonfire.Web.Views.DashboardLive do
  @moduledoc """
  The main instance home page, mainly for guests visiting the instance
  """
  use Bonfire.UI.Common.Web, :surface_live_view
  use_if_enabled(Bonfire.UI.Common.Web.Native, :view)

  declare_nav_link(l("Home"), page: "home", icon: "ph:house-duotone")

  # on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.UserRequired]}
  # TEMP: for testing native app
  on_mount {LivePlugs,
            [
              Bonfire.UI.Me.LivePlugs.LoadCurrentUser,
              Bonfire.UI.Me.LivePlugs.OfferInstanceSetup
            ]}

  # declared so the saved order is found after a restart. No `scopes:`: with `:user`, members would get an empty "Widgets" settings page
  Settings.declare_key([:ui, :widget_order, :dashboard_main_widgets],
    category: :look_widgets,
    name: l("Order of the dashboard's main widgets"),
    type: :map
  )

  Settings.declare_key([:ui, :widget_order, :dashboard_sidebar_widgets],
    category: :look_widgets,
    name: l("Order of the dashboard's sidebar widgets"),
    type: :map
  )

  def mount(params, _session, socket) do
    current_user = current_user(socket)
    is_guest? = is_nil(current_user)

    # the flavour's defaults, then the instance's and this person's choices; a member changes them in edit mode
    widget_assigns = Bonfire.UI.Common.Widgets.place_assigns(__MODULE__, current_user)

    page_title = l("Active discussions")

    {:ok,
     socket
     |> assign(
       page: "about",
       selected_tab: :about,
       
       page_header: false,
       # the feed widget's tabs link to `?feed=<slug>`
       requested_feed: e(params, "feed", nil),
       is_guest?: is_guest?,
       without_sidebar: is_guest?,
       no_header: is_guest?,
       page_title: page_title,
       loading: true,
       feed: nil,
       feed_id: nil,
       feed_ids: nil,
       feed_component_id: nil,
       page_info: nil,
       show_search_filters: false
     )
     |> assign(widget_assigns)
     # TODO: only assign for native?
     |> assign(tab_assigns("home"))}
  end

  # @decorate time()
  # def handle_params(params, _url, socket) do
  #   # debug(params, "param")

  #   context = assigns(socket)[:__context__]

  #   feed_name =
  #     if module_enabled?(Bonfire.Social.Pins, context) and
  #          Settings.get(
  #            [Bonfire.UI.Social.FeedsLive, :curated],
  #            false,
  #            context
  #          ) do
  #       :curated
  #     else
  #       e(assigns(socket), :live_action, nil) ||
  #         Settings.get(
  #           [Bonfire.UI.Social.FeedLive, :default_feed],
  #           :my,
  #           context
  #         )
  #     end

  #   {
  #     :noreply,
  #     socket
  #     |> assign(
  #       Bonfire.Social.Feeds.LiveHandler.feed_default_assigns(
  #         {
  #           feed_name,
  #           params
  #         },
  #         socket
  #       )
  #     )
  #   }
  # end

  def handle_event("select_tab", %{"selection" => tab}, socket) do
    {:noreply,
     socket
     |> assign(tab_assigns(tab))}
  end

  def tab_assigns(tab) do
    {header_menu, toolbar_trailing, navigation_menu, page_title} =
      case tab do
        "home" ->
          {:home_header_menu, :home_toolbar_trailing, :home_navigation_menu, "Home"}

        "notifications" ->
          {:notifications_header_menu, :notifications_toolbar_trailing,
           :notifications_navigation_menu, "Notifications"}

        "profile" ->
          {:profile_header_menu, :profile_toolbar_trailing, :profile_navigation_menu, "Profile"}

        _ ->
          {nil, nil, nil, ""}
      end

    [
      selected_tab: tab,
      header_menu: header_menu,
      navigation_menu: navigation_menu,
      page_title: page_title,
      toolbar_trailing: toolbar_trailing
    ]
  end
end
