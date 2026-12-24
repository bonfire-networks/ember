defmodule Bonfire.Web.Views.PublicPagesCacheTest do
  use Ember.ConnCase, async: false

  @public_pages ["/about", "/about/rules", "/conduct", "/privacy", "/impressum", "/changelog"]

  test "logged-in public pages are interactive and never publicly cacheable" do
    account = fake_account!()
    user = fake_user!(account)

    for path <- @public_pages do
      conn =
        [user: user, account: account]
        |> conn()
        |> get(path)

      assert get_resp_header(conn, "cache-control") == ["private, no-store"]
      assert conn.resp_body =~ "bonfire_live"
      refute conn.resp_body =~ ~s(data-live-socket="false")
    end
  end
end
