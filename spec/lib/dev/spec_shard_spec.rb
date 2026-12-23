require "fileutils"
require "tmpdir"
require_relative "../../../lib/dev/spec_shard"

RSpec.describe SpecShard do
  def with_tree(files)
    Dir.mktmpdir do |root|
      files.each do |path, lines|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, "x\n" * lines)
      end
      yield(root)
    end
  end

  def shard(root, selection, index, total)
    described_class.new(
      root:, selection:, index: index.to_s, total: total.to_s
    ).files
  end

  def all_shards(root, selection, total)
    (1..total).map { |index| shard(root, selection, index, total) }
  end

  def full_tree
    {
      "spec/models/a_spec.rb" => 50,
      "spec/models/b_spec.rb" => 40,
      "spec/requests/c_spec.rb" => 30,
      "spec/system/d_spec.rb" => 20,
      "spec/system/e_spec.rb" => 10,
      "spec/system/nested/f_spec.rb" => 5,
      "spec/support/helper.rb" => 99,
      "cli/spec/hprb/g_spec.rb" => 25,
      "cli/spec/bin/h_spec.rb" => 15
    }
  end

  def unit_files
    %w[
      cli/spec/bin/h_spec.rb
      cli/spec/hprb/g_spec.rb
      spec/models/a_spec.rb
      spec/models/b_spec.rb
      spec/requests/c_spec.rb
    ]
  end

  def system_files
    %w[
      spec/system/d_spec.rb
      spec/system/e_spec.rb
      spec/system/nested/f_spec.rb
    ]
  end

  it "splits the unit selection with each file in exactly one shard" do
    with_tree(full_tree) do |root|
      shards = all_shards(root, "unit", 2)

      expect(shards.flatten).to match_array(unit_files)
      expect(shards.flatten.uniq.size).to eq(unit_files.size)
    end
  end

  it "splits the system selection with each file in exactly one shard" do
    with_tree(full_tree) do |root|
      shards = all_shards(root, "system", 2)

      expect(shards.flatten).to match_array(system_files)
      expect(shards.flatten.uniq.size).to eq(system_files.size)
    end
  end

  it "puts every file of the selection in one shard of one" do
    with_tree(full_tree) do |root|
      unit = shard(root, "unit", 1, 1)
      system = shard(root, "system", 1, 1)

      expect(unit).to eq(unit_files)
      expect(system).to eq(system_files)
    end
  end

  it "balances the shards by line count, largest file first" do
    tree = {
      "spec/a_spec.rb" => 60,
      "spec/b_spec.rb" => 50,
      "spec/c_spec.rb" => 40,
      "spec/d_spec.rb" => 20
    }
    with_tree(tree) do |root|
      shards = all_shards(root, "unit", 2)

      expect(shards).to eq([
        %w[spec/a_spec.rb spec/d_spec.rb],
        %w[spec/b_spec.rb spec/c_spec.rb]
      ])
    end
  end

  it "breaks a tie on line count by path" do
    tree = {"spec/b_spec.rb" => 10, "spec/a_spec.rb" => 10}
    with_tree(tree) do |root|
      shards = all_shards(root, "unit", 2)

      expect(shards).to eq([["spec/a_spec.rb"], ["spec/b_spec.rb"]])
    end
  end

  it "gives the same shards whatever order the filesystem lists files in" do
    with_tree(full_tree) do |root|
      forward = all_shards(root, "unit", 3)
      allow(Dir).to receive(:glob).and_wrap_original do |glob, *args, **opts|
        glob.call(*args, **opts).reverse
      end

      reversed = all_shards(root, "unit", 3)

      expect(reversed).to eq(forward)
    end
  end

  it "leaves the extra shards empty when shards outnumber files" do
    with_tree(full_tree) do |root|
      shards = all_shards(root, "system", 5)

      expect(shards.count(&:empty?)).to eq(2)
      expect(shards.flatten).to match_array(system_files)
    end
  end

  it "rejects an index of 0" do
    with_tree(full_tree) do |root|
      expect { shard(root, "unit", 0, 2) }
        .to raise_error(SpecShard::InvalidArgument, "index must be at least 1")
    end
  end

  it "rejects an index above the total" do
    with_tree(full_tree) do |root|
      expect { shard(root, "unit", 3, 2) }.to raise_error(
        SpecShard::InvalidArgument, "index must be between 1 and 2, got 3"
      )
    end
  end

  it "rejects a total of 0" do
    with_tree(full_tree) do |root|
      expect { shard(root, "unit", 1, 0) }
        .to raise_error(SpecShard::InvalidArgument, "total must be at least 1")
    end
  end

  it "rejects a non-numeric index" do
    with_tree(full_tree) do |root|
      expect { shard(root, "unit", "x", 2) }.to raise_error(
        SpecShard::InvalidArgument, %(index must be a whole number, got "x")
      )
    end
  end

  it "rejects a non-numeric total" do
    with_tree(full_tree) do |root|
      expect { shard(root, "unit", 1, "2.5") }.to raise_error(
        SpecShard::InvalidArgument, %(total must be a whole number, got "2.5")
      )
    end
  end

  it "rejects an unknown selection" do
    with_tree(full_tree) do |root|
      expect { shard(root, "other", 1, 2) }.to raise_error(
        SpecShard::InvalidArgument,
        %(unknown selection "other", expected one of system, unit)
      )
    end
  end
end
