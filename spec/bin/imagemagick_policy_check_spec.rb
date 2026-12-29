require "open3"
require "tmpdir"

RSpec.describe "bin/imagemagick-policy-check" do
  def fake_magick = <<~'RUBY'
    #!/usr/bin/env ruby
    outcomes = ENV.fetch("FAKE_OUTCOMES", "").split(",").to_h { |pair|
      pair.split("=")
    }
    key =
      case ARGV.first
      when /\AMVG:/ then "MVG"
      when /\AMSL:/ then "MSL"
      when /\ATEXT:/ then "TEXT"
      when /\Ahttps?:/ then "URL"
      when /\.png\z/ then "JPEG"
      when /\.jpg\z/ then "RGB"
      end
    if key == "JPEG"
      png = File.binread(ARGV.first)
      unless png.start_with?("\x89PNG".b) && png.end_with?("IEND\xAEB`\x82".b)
        warn("magick: improper image header")
        exit(1)
      end
    end
    default = %w[MVG MSL TEXT URL].include?(key) ? "refused" : "ok"
    case outcomes.fetch(key, default)
    when "refused"
      warn("magick: attempt to perform an operation not allowed by the " \
        "security policy `#{key}' @ error/constitute.c/IsCoderAuthorized/426")
      exit(1)
    when "unauthorized"
      warn("magick: not authorized `#{key}' @ error/constitute.c/ReadImage/412")
      exit(1)
    when "refused-but-read"
      warn("magick: attempt to perform an operation not allowed by the " \
        "security policy `#{key}'")
    when "broken"
      warn("magick: unable to read font")
      exit(1)
    when "short"
      print("x")
    else
      print("x" * 192) if key == "RGB"
    end
  RUBY

  def run_check(outcomes = "")
    script = File.expand_path("../../bin/imagemagick-policy-check", __dir__)
    Dir.mktmpdir do |dir|
      fake = File.join(dir, "magick")
      File.write(fake, fake_magick)
      File.chmod(0o755, fake)
      env = {
        "PATH" => "#{dir}:#{ENV.fetch("PATH")}",
        "FAKE_OUTCOMES" => outcomes
      }
      Bundler.with_original_env { Open3.capture3(env, "ruby", script) }
    end
  end

  it "exits 0 when every coder is refused and the raster pipeline works" do
    out, _err, status = run_check

    expect(status.exitstatus).to eq(0)
    expect(out).to include("MVG: refused")
    expect(out).to end_with("ok\n")
  end

  it "exits 0 when a refusal says not authorized" do
    out, _err, status = run_check("MVG=unauthorized")

    expect(status.exitstatus).to eq(0)
    expect(out).to include("MVG: refused")
  end

  it "exits 1 when a read succeeds but prints the refusal text" do
    _out, err, status = run_check("TEXT=refused-but-read")

    expect(status.exitstatus).to eq(1)
    expect(err).to include("TEXT was not refused by the policy")
  end

  %w[MVG MSL TEXT URL].each do |coder|
    it "exits 1 when ImageMagick reads #{coder} input" do
      _out, err, status = run_check("#{coder}=ok")

      expect(status.exitstatus).to eq(1)
      expect(err).to include("#{coder} was not refused by the policy")
    end
  end

  it "exits 1 when a read fails without a policy refusal" do
    _out, err, status = run_check("TEXT=broken")

    expect(status.exitstatus).to eq(1)
    expect(err).to include("TEXT was not refused by the policy")
  end

  it "exits 1 when the PNG read or JPEG write fails" do
    _out, err, status = run_check("JPEG=broken")

    expect(status.exitstatus).to eq(1)
    expect(err).to include("PNG to JPEG failed")
  end

  it "exits 1 when the RGB write fails" do
    _out, err, status = run_check("RGB=broken")

    expect(status.exitstatus).to eq(1)
    expect(err).to include("JPEG to RGB failed")
  end

  it "exits 1 when the RGB output has the wrong size" do
    _out, err, status = run_check("RGB=short")

    expect(status.exitstatus).to eq(1)
    expect(err).to include("JPEG to RGB failed")
  end
end
