defmodule Bonfire.Web.Views.PublicPagesTest do
  @moduledoc """
  The instance's public pages besides the homepage (about, conduct, privacy, impressum, changelog): what each shows, its text when none is configured, and its layout for guests and members.

  The components those pages are made of (the moderators, the community rules and links) are tested in the extension that defines them.
  """
  use Ember.ConnCase, async: false

  # guest tests check the static render (`get_conn_render`): a guest has no LiveView socket, and `visit` would connect one. Signed-in tests use `visit`

  alias Bonfire.UI.Common.GuestBoardLive

  setup do
    # cached for hours: start every test from the current DB state
    Bonfire.Me.Users.list_declared_moderators(cache: :reset)
    :ok
  end

  describe "guest about" do
    test "renders the board as one sheet with its own heading and current nav" do
      conn()
      |> get_conn_render("/about")
      |> assert_has("#guest-board")
      |> assert_has("#guest-board-nav a[aria-current=page]", text: "About")
      # About is a single sheet on the board's canvas, not a stack of cards
      |> assert_has("#guest-board[data-page=about] article#about-page")
      |> assert_has("#guest-board article#about-page", count: 1)
      # the tagline is the guest Home's
      |> assert_has("#guest-board h1#about-title",
        text: "About " <> GuestBoardLive.instance_name()
      )
      |> refute_has("#about-page #about-tagline")
      # what a guest can do without an account is a row of How this community works
      |> assert_has("#community-guest-access", text: "Public posts are readable")
    end

    test "a section's address shows the About page" do
      conn()
      |> get_conn_render("/about/rules")
      |> assert_has("#guest-board[data-page=about] article#about-page", count: 1)
      |> assert_has("#guest-board-nav a[aria-current=page]", text: "About")
    end

    test "lists the moderators, with the community links" do
      Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [
        {"Community handbook", "https://example.org/handbook"}
      ])

      admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      conn()
      |> get_conn_render("/about")
      # About is how the place is run: its links are a section there too (and in the header's menu)
      |> assert_has("#about-page #community-links a[href='https://example.org/handbook']")
      |> assert_has(
        "#mods [data-role=widget-user-row] a[href='/character/#{admin.character.username}']",
        text: admin.profile.name
      )
    end
  end

  describe "guest code of conduct" do
    test "renders the board with the conduct text and current nav" do
      Process.put([:bonfire, :terms, :conduct], "Be **kind** to each other.")

      conn()
      |> get_conn_render("/conduct")
      |> assert_has("#guest-board #guest-board-sheet h1[data-role=page-title]",
        text: "Code of conduct"
      )
      |> assert_has("#guest-board-nav a[aria-current=page]", text: "Code of conduct")
      |> assert_has("#conduct-body strong", text: "kind")
      |> refute_has("[data-id=right_nav_and_widgets]")
    end
  end

  describe "guest privacy policy and impressum" do
    test "render in the board's sheet, reached from its footer" do
      Process.put([:bonfire, :terms, :privacy], "We keep **as little** as we can.")

      conn()
      |> get_conn_render("/privacy")
      |> assert_has("#guest-board #guest-board-sheet h1[data-role=page-title]",
        text: "Privacy policy"
      )
      |> assert_has("#privacy-body strong", text: "as little")
      |> assert_has("#guest-board-footer a[href='/privacy']", text: "Privacy")
      # in the pages menu, marked as the current page
      |> assert_has("#guest-board-nav a[aria-current=page]", text: "Privacy")
      |> refute_has("[data-id=right_nav_and_widgets]")
    end

    test "privacy points to the Bonfire project's policy when none is configured" do
      Process.put([:bonfire, :terms, :privacy], "")

      conn()
      |> get_conn_render("/privacy")
      |> assert_has("#privacy-body a[href='https://bonfirenetworks.org/privacy']")
    end

    test "impressum shows its text and the community links" do
      Process.put([:bonfire, :terms, :impressum], "Run by **Example Collective**.")

      Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [
        {"Community handbook", "https://example.org/handbook"}
      ])

      conn()
      |> get_conn_render("/impressum")
      |> assert_has("#guest-board #guest-board-sheet h1[data-role=page-title]", text: "Impressum")
      |> assert_has("#impressum-body strong", text: "Example Collective")
      |> assert_has("#guest-board-sheet #community-links a[href='https://example.org/handbook']",
        text: "Community handbook"
      )
      |> assert_has("#guest-board-footer a[href='/impressum']")
    end
  end

  describe "changelog" do
    test "shows the release notes to guests" do
      conn()
      |> get_conn_render("/changelog")
      |> assert_has("[data-role=widget-body] h1", text: "Changelog")
    end

    test "shows the release notes to signed-in users" do
      account = fake_account!()

      conn(user: fake_user!(account), account: account)
      |> visit("/changelog")
      |> assert_has("[data-role=widget-body] h1", text: "Changelog")
    end
  end

  describe "signed-in users" do
    setup do
      account = fake_account!()
      user = fake_user!(account)
      {:ok, conn: conn(user: user, account: account)}
    end

    test "find the admins on About, since they never see the guest home", %{conn: conn} do
      admin = fake_admin!(fake_account!())
      Bonfire.Me.Users.list_declared_moderators(cache: :reset)

      conn
      |> visit("/about")
      |> assert_has("#member-about #mods [data-role=widget-user-row] a",
        text: "@#{admin.character.username}"
      )
    end

    test "share the guest About content inside the signed-in layout", %{conn: conn} do
      # a configured banner is the guest Home's, not About's
      Process.put([:bonfire, :ui, :theme, :instance_image], "https://example.org/banner.png")

      conn
      |> visit("/about")
      |> refute_has("#guest-board")
      |> assert_has("#member-about h1#about-title")
      |> assert_has("#member-about #community-expectations")
      |> refute_has("[data-role=guest-board-banner]")
    end

    test "get the flavour's widgets in About's sidebar, in its order", %{conn: conn} do
      Process.put([:bonfire, Bonfire.Web.Views.AboutLive, :widgets],
        sidebar: [:wishes, :popular_topics]
      )

      # the widgets a flavour shows on every page sit in the same sidebar, under About's own
      Process.put([:bonfire_ui_common, Bonfire.UI.Common.LayoutLive, :widgets], [])

      Process.put(
        [:bonfire_ui_common, Bonfire.UI.Common.WidgetFeedbackLive, :url],
        "https://wishes.example.local/form"
      )

      conn
      |> visit("/about")
      |> assert_has("[data-id=secondary_sidebar_widgets] [data-widget-id=wishes]", count: 1)
      |> assert_has(
        "[data-id=secondary_sidebar_widgets] [data-widget-id=wishes] ~ [data-widget-id=popular_topics]",
        count: 1
      )
    end

    test "get the flavour's widgets in About's main area, as guests do", %{conn: conn} do
      Process.put([:bonfire, Bonfire.Web.Views.AboutLive, :widgets],
        main: [:wishes, :community_links],
        sidebar: []
      )

      Process.put(
        [:bonfire_ui_common, Bonfire.UI.Common.WidgetFeedbackLive, :url],
        "https://wishes.example.local/form"
      )

      for session <- [visit(conn, "/about"), get_conn_render(conn(), "/about?cache=skip")] do
        session
        |> assert_has(
          "#about-page [data-widget-id=wishes] ~ [data-widget-id=community_links]",
          count: 1
        )
        |> refute_has("#about-page [data-widget-id=mods]")
      end
    end

    test "get the signed-in About page at a section's address too", %{conn: conn} do
      conn
      |> visit("/about/rules")
      |> refute_has("#guest-board")
      |> assert_has("#member-about h1#about-title")
    end

    test "keep the regular Privacy and Impressum layouts", %{conn: conn} do
      Process.put([:bonfire, :terms, :impressum], "Run by Example Collective.")

      conn
      |> visit("/privacy")
      |> refute_has("#guest-board")

      conn
      |> visit("/impressum")
      |> refute_has("#guest-board")
    end

    test "keep the regular Code of conduct layout", %{conn: conn} do
      conn
      |> visit("/conduct")
      |> refute_has("#guest-board")
      |> assert_has("[data-id=main_section]")
    end
  end
end
