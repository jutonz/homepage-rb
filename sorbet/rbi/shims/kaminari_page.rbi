# typed: true

# Kaminari defines `page` and `per` on each model at runtime, so no
# gem RBI declares them. These declarations give them the return type
# they have at runtime.
#
# An RBI applies to the static checker only, so nothing here runs.
# `sorbet/type_assertions/kaminari_page.rb` asserts that this
# declaration still narrows.
class Galleries::Image::PrivateAssociationRelation
  sig do
    params(num: T.untyped)
      .returns(Galleries::Image::PrivateAssociationRelation)
  end
  def page(num = nil); end

  sig do
    params(num: T.untyped)
      .returns(Galleries::Image::PrivateAssociationRelation)
  end
  def per(num); end
end
