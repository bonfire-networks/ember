# TODO: remove: `mix bonfire.localise.extract` now emits the object type names itself, once every dep is compiled. Here, they depended on compile order: a flavour doesn't depend on every extension it lists, so the names of those compiled after it were missed.
# defmodule Ember.Localise do
#   @moduledoc """
#   Registers the object type names for gettext extraction, at compile time.
#
#   See `Bonfire.Common.Localise.localise_object_type_names/0` for why this belongs to a flavour extension rather than to `bonfire_common` or the root app.
#   """
#
#   use Bonfire.Common.Localise
#
#   Bonfire.Common.Localise.localise_object_type_names()
# end
