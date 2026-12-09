require "rails_helper"

RSpec.describe Issues::GithubPullUrl do
  {
    "http://github.com/o/r/pull/12" => "12",
    "https://WWW.GITHUB.COM/o/r/pull/12" => "12",
    "https://github.com:8080/o/r/pull/12" => "12",
    "https://u:p@github.com/o/r/pull/12" => "12",
    "https://github.com/o/r/pull/12/files" => "12",
    "https://github.com/o/r/pull/12/" => "12",
    "https://github.com/o/r/pull/12?x=1" => "12",
    "https://github.com/o/r/pull/12#issuecomment-9" => "12",
    "https://github.com/o/r/pull/0012" => "0012"
  }.each do |url, number|
    it "returns #{number} for #{url}" do
      result = described_class.number(url)

      expect(result).to eq(number)
    end
  end

  [
    "https://github.com/o/r/issues/12",
    "https://github.com/o/r/pull/12abc",
    "https://github.com/o/r/pull/12.5",
    "https://github.com/o/r/pull/%D9%A1%D9%A2",
    "https://github.com/o/r/pull/",
    "https://github.com/o/r/pulls/12",
    "https://github.com/o/r/PULL/12",
    "https://github.com/o/pull/12",
    "https://github.com//r/pull/12",
    "https://github.com/o//pull/12",
    "https://github.com/x/o/r/pull/12",
    "https://github.com./o/r/pull/12",
    "https://gist.github.com/o/r/pull/12",
    "https://github.com.evil.test/o/r/pull/12",
    "https://evilgithub.com/o/r/pull/12",
    "ssh://github.com/o/r/pull/12",
    "http:/o/r/pull/12",
    "https://a b.com/o/r/pull/12",
    ""
  ].each do |url|
    it "returns nil for #{url.inspect}" do
      result = described_class.number(url)

      expect(result).to be_nil
    end
  end
end
