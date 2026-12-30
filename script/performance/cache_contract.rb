# frozen_string_literal: true
# SPDX-License-Identifier: GPL-3.0-only

abort unless ActiveRecord::Base.connection.current_database == "bench"
abort unless ENV["BENCH_DISPOSABLE_CACHE"] == "1" && ENV["OPENPROJECT_CACHE__MEMCACHE__SERVER"] == "oepcontract:11211"

class StrictObject < Hash
  def []=(key, value)
    raise "Duplicate JSON key #{key}" if key?(key)

    super
  end
end

module ValidateRepresentation
  def as_json(...)
    super.tap do |result|
      raise "Non-JSON value in nested representation" unless result == JSON.parse(JSON.dump(result))
      Thread.current[:verified] += 1
    end
  end
end

API::V3::WorkPackages::WorkPackageRepresenter.prepend(ValidateRepresentation)
module BatchProbe
  def read_multi(*keys, **options)
    raise Timeout::Error if Thread.current[:simulate_timeout]

    super.tap { |entries| Thread.current[:hits] << entries.size }
  end
end
Rails.cache.singleton_class.prepend(BatchProbe)

def render_page(login, size)
  RequestStore.clear!
  Thread.current[:verified] = 0
  Thread.current[:hits] = []
  User.current = User.find_by!(login:)
  scope = WorkPackage.visible(User.current).order(id: :desc)
  raw = API::V3::WorkPackages::WorkPackageCollectionRepresenter.new(
    scope, self_link: "/api/v3/work_packages", groups: [], total_sums: nil,
    page: 1, per_page: size, current_user: User.current
  ).to_json
  JSON.parse(raw, object_class: StrictObject)
  abort "Missing nested validation" unless Thread.current[:verified] == size
  puts "CONTRACT #{login} #{size} #{Thread.current[:hits]} #{Digest::SHA256.hexdigest(raw)}"
  raw
end

%w[admin benchreader].each do |login|
  Rails.cache.clear
  cold = render_page(login, 20)
  abort unless Thread.current[:hits] == [0]
  abort unless render_page(login, 20) == cold && Thread.current[:hits] == [20]
  Rails.cache.clear
  render_page(login, 10)
  abort unless render_page(login, 20) == cold && Thread.current[:hits] == [10]
  Thread.current[:simulate_timeout] = true
  abort unless render_page(login, 20) == cold
  Thread.current[:simulate_timeout] = false
  render_page(login == "admin" ? "benchreader" : "admin", 20)
  abort unless render_page(login, 20) == cold
end
