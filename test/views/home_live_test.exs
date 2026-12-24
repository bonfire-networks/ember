defmodule Bonfire.Web.Views.HomeLiveTest do
  @moduledoc """
  The guest home: its board, which widgets it shows by default, and turning them on and off.

  The widgets themselves (the moderators, the groups, the Spotlight, the community rules and links) are tested in the extension that defines them.
  """
  use Ember.ConnCase, async: false

  import Bonfire.Common.Extend, only: [extension_enabled?: 1]
  import Bonfire.Common.Utils, only: [maybe_apply: 4]

  # guest tests check the static render (`get_conn_render`): a guest has no LiveView socket, and `visit` would connect one. Signed-in tests use `visit`

  alias Bonfire.UI.Common.GuestBoardLive
  alias Bonfire.UI.Me.WidgetIntroLive
  alias Bonfire.Social.Pins
  alias Bonfire.Posts

  # a flavour can replace this page with its own (as federated_archives does), which these tests don't describe
  flavour = to_string(Bonfire.Application.flavour())

  if flavour != "ember" and
       Enum.any?(
         ["extensions", "deps"],
         &File.exists?("#{&1}/#{flavour}/priv/templates/lib/bonfire/web/views/home_live.ex")
       ) do
    @moduletag skip: "the #{flavour} flavour has its own HomeLive"
  end

  setup do
    # these loaders are cached for hours: start every test from the current DB state
    Bonfire.Me.Users.list_declared_moderators(cache: :reset)
    Pins.list_spotlight_activities(cache: :reset)
    WidgetIntroLive.people(cache: :reset)

    # not every flavour has groups
    maybe_apply(
      Bonfire.UI.Groups.WidgetGroupsCarouselLive,
      :list_guest_groups,
      [[cache: :reset]],
      fallback_return: nil
    )

    :ok
  end

  describe "guest home" do
    test "renders the public board shell with real navigation" do
      invite_only(false)

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board #guest-board-home", text: GuestBoardLive.instance_name())
      |> assert_has("#guest-board-icon[aria-hidden=true] img")
      |> assert_has("#guest-board-nav a[aria-current=page]", text: "Explore")
      |> assert_has("#guest-board-nav a[href='/about']", text: "About")
      |> assert_has("#guest-board-nav a[href='/conduct']", text: "Code of conduct")
      # the actions on every width, and the privacy page and the software's project in the pages menu
      |> assert_has("#guest-board-signin[href='/login']", text: "Sign in")
      |> assert_has("#guest-board-signup[href='/signup']", text: "Sign up")
      |> assert_has("#guest-board-nav a[href='/privacy']", text: "Privacy")
      |> assert_has(
        "#guest-board-nav a[href='#{Bonfire.UI.Common.ImpressumLive.powered_by_url()}']",
        text: "About Bonfire Networks"
      )
      # the introduction heads Home's sheet: the instance name as the page heading, the tagline, then who is here and whether it takes new members
      |> assert_has("#guest-home h1#about-title", text: GuestBoardLive.instance_name())
      |> assert_has("#guest-home #about-tagline")
      |> assert_has("#guest-home #community-glance [data-role=joining]",
        text: "Open to new members"
      )
      # no breadcrumb
      |> refute_has("#guest-board-home", text: "Public activity")
      |> refute_has("#guest-board a", text: "About this community")
      |> assert_has("#feed_heading", text: "Recent activity")
      |> assert_has("#guest-board-footer a[href='/privacy']", text: "Privacy")
      # the board owns its chrome: no widgets sidebar, and no mobile dock, since its header carries the actions
      |> refute_has("[data-id=right_nav_and_widgets]")
      |> refute_has("#dock-instance-home")
      |> refute_has("#dock-login-action")
    end

    test "with an external sign-up page, the header has the same sign-up link as About's" do
      # a contact is set too: the sign-up page wins, since that is where an account comes from
      with_invite_contact()

      Repatch.patch(Bonfire.UI.Me.LoginLive, :external_signup_url, [mode: :shared], fn ->
        "https://jacobin.de/join"
      end)

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board-signup[href='https://jacobin.de/join']", text: "Sign up")
      |> refute_has("#guest-board a[href^='mailto:']")
    end

    test "the header offers the same invitation action as About's when a contact is configured" do
      with_invite_contact()

      conn()
      |> get_conn_render("/")
      |> assert_has("#guest-board-signup[href^='mailto:invites@example.org']",
        text: "Request an invite"
      )
      # messaging the moderators is their widget's, not repeated beside the invitation or in the introduction
      |> refute_has("#guest-board header a", text: "Message the moderators")
      |> refute_has("#guest-home header a", text: "Message the moderators")
    end

    # About lays out its own sheet (`bare`), so the board draws no banner above it
    test "shows the configured banner, and About doesn't" do
      Process.put([:bonfire, :ui, :theme, :instance_image], "https://example.org/banner.png")

      # positive first, so the refute below isn't vacuous
      conn()
      |> get_conn_render("/?cache=skip")
      |> assert_has("#guest-home [data-role=guest-board-banner]")

      conn()
      |> get_conn_render("/about?cache=skip")
      |> assert_has("#about-page")
      |> refute_has("[data-role=guest-board-banner]")
    end

    test "hides Spotlight entirely when nothing is pinned" do
      conn()
      |> get_conn_render("/")
      |> refute_has("[data-widget-id=instance_pinned] aside")
      |> refute_has("[data-role=widget-empty-state]")
    end

    test "shows public instance pins in Spotlight, without arrows for a single item" do
      pin_to_spotlight!(["a public post in the guest spotlight"])

      conn()
      |> get_conn_render("/")
      |> assert_has("[data-widget-id=instance_pinned] [data-role=widget-heading]",
        text: "Spotlight"
      )
      |> assert_has("[data-widget-id=instance_pinned] [data-role=pinned_card]",
        text: "a public post in the guest spotlight"
      )
      |> refute_has("[data-widget-id=instance_pinned] [data-carousel-scroll]")
    end

    test "hides Spotlight when the instance turns it off" do
      pin_to_spotlight!(["pinned but spotlight disabled"])

      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :include, :instance_pinned], false)

      conn()
      |> get_conn_render("/")
      |> refute_has("[data-widget-id=instance_pinned]")
      # the post itself is public, so it may still appear in Recent activity
      |> refute_has("[data-role=pinned_card]")
    end

    if extension_enabled?(:bonfire_ui_groups) do
      test "hides the groups section when the instance turns it off" do
        creator = fake_user!(fake_account!())

        Bonfire.Classify.Simulate.fake_group!(creator, %{
          name: "Group while disabled",
          visibility: "global"
        })

        Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :include, :groups], false)

        conn()
        |> get_conn_render("/")
        |> refute_has("[data-widget-id=groups]")
      end
    end

    test "by default leaves the moderators to About" do
      _admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      # the positive first: About lists them
      conn()
      |> get_conn_render("/about")
      |> assert_has("#about-page #mods")

      conn()
      |> get_conn_render("/?cache=skip")
      |> refute_has("#guest-home #mods")
    end

    if extension_enabled?(:bonfire_community_rules) do
      test "by default leaves the rules to About" do
        with_rules()

        # the positive first: About lists them
        conn()
        |> get_conn_render("/about")
        |> assert_has("#about-page [data-id=widget_rules]", text: "Be kind")

        conn()
        |> get_conn_render("/?cache=skip")
        |> refute_has("#guest-home [data-widget-id=community_rules]")
      end
    end

    test "by default leaves the community links out of its widgets and footer, to the header menu and About" do
      Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [
        {"Community handbook", "https://example.org/handbook"}
      ])

      conn()
      |> get_conn_render("/?cache=skip")
      |> refute_has("#guest-home [data-widget-id=community_links]")
      |> assert_has(
        "#guest-board-nav [data-role=guest-board-menu-link] a[href='https://example.org/handbook']"
      )
      |> refute_has("#guest-board-footer a[href='https://example.org/handbook']")

      conn()
      |> get_conn_render("/about?cache=skip")
      |> assert_has("#about-page #community-links a[href='https://example.org/handbook']")
    end
  end

  describe "guest home with the community sections on it" do
    # moderators and rules are on About by default; these tests put them on Home, as an admin can (Widgets › Homepage)
    setup do
      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :widgets],
        main: [
          :intro,
          :mods,
          :community_links,
          :community_rules,
          :instance_pinned,
          :groups,
          :feed
        ]
      )

      :ok
    end

    test "the homepage shows recent activity unless the instance turns it off" do
      conn()
      |> get_conn_render("/")
      |> assert_has("#feed_heading", text: "Recent activity")

      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :include, :feed], false)

      conn()
      |> get_conn_render("/")
      |> refute_has("#feed_heading")
    end

    test "the introduction is the homepage's first widget, and an admin can turn it off" do
      # skip the static copy of `/`, which an earlier test may have generated with its own widgets
      first_widget =
        conn()
        |> get("/?cache=skip")
        |> html_response(200)
        |> Floki.parse_document!()
        |> Floki.find("#home_main_widgets [data-widget-id]")
        |> Enum.flat_map(&Floki.attribute(&1, "data-widget-id"))
        |> List.first()

      assert first_widget == "intro"

      conn()
      |> get_conn_render("/?cache=skip")
      |> assert_has("[data-widget-id=intro] #about-tagline")

      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :include, :intro], false)

      conn()
      |> get_conn_render("/?cache=skip")
      |> refute_has("#about-tagline")
    end

    test "the community links are one of the homepage's widgets" do
      Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [
        {"Community handbook", "https://example.org/handbook"}
      ])

      conn()
      |> get_conn_render("/")
      |> assert_has(
        "[data-widget-id=community_links] #community-links a[href='https://example.org/handbook']"
      )
    end

    if extension_enabled?(:bonfire_community_rules) do
      test "the community rules are one of the homepage's widgets" do
        with_rules()

        conn()
        |> get_conn_render("/")
        |> assert_has("[data-widget-id=community_rules]", text: "Be kind")
      end
    end

    test "the moderators are one of the homepage's widgets" do
      _admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      conn()
      |> get_conn_render("/")
      |> assert_has("[data-widget-id=mods] #mods [data-role=widget-user-row] a")
    end

    test "widgets the instance puts on the homepage show for visitors" do
      # Config.get reads these per test process
      Process.put([:bonfire, Bonfire.Web.Views.HomeLive, :widgets], main: [:custom_text])

      Process.put([:bonfire_ui_common, Bonfire.UI.Common.Widgets, :custom], %{
        text: %{title: "Start here", text: "Hello **visitors**"}
      })

      conn()
      |> get_conn_render("/")
      |> assert_has("#home_main_widgets", text: "Start here")
      |> assert_has("#home_main_widgets strong", text: "visitors")
    end
  end

  test "signed-in users are redirected to their dashboard" do
    account = fake_account!()

    conn(user: fake_user!(account), account: account)
    |> visit("/")
    |> refute_has("#guest-board")
    |> assert_path("/dashboard")
  end

  defp invite_only(bool) do
    Repatch.patch(Bonfire.Me.Accounts, :instance_is_invite_only?, [mode: :shared], fn -> bool end)
  end

  defp with_invite_contact do
    invite_only(true)

    Process.put(
      [:bonfire, :ui, :theme, :instance_welcome, :invite_contact_email],
      "invites@example.org"
    )
  end

  if extension_enabled?(:bonfire_community_rules) do
    defp with_rules do
      Repatch.patch(
        Bonfire.CommunityRules,
        :get_instance_rules_sections,
        [mode: :shared],
        fn _opts ->
          [%{sections: [%{rules: [%{name: "Be kind"}, %{name: "No spam"}]}]}]
        end
      )
    end
  end

  defp pin_to_spotlight!(bodies) do
    admin = fake_admin!(fake_account!())

    for body <- bodies do
      {:ok, post} =
        Posts.publish(
          current_user: admin,
          post_attrs: %{post_content: %{html_body: body}},
          boundary: "public"
        )

      Pins.pin(admin, post, :instance)
    end

    Pins.list_spotlight_activities(cache: :reset)
  end
end
