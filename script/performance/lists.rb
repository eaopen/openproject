# frozen_string_literal: true
# SPDX-License-Identifier: GPL-3.0-only

abort unless ActiveRecord::Base.connection.current_database == "bench"
puts "PROFILE #{Rails.cache.class} #{WorkPackage.count}"
module PermissionCounts
  def allowed_in_project?(...)
    Thread.current[:checks] += 1 if Thread.current[:checks]
    super
  end
end
User.prepend(PermissionCounts)

%w[admin benchreader].product([20, 100]).each do |login, size|
  rows = 18.times.map do
    ActiveRecord::Base.connection_pool.clear_query_cache
    RequestStore.clear!
    User.current = User.find_by!(login:)
    Thread.current[:checks] = 0
    counters = Hash.new(0)
    listener = lambda do |name, _, _, _, payload|
      counters[name] += 1 unless payload[:cached]
    end
    ActiveSupport::Notifications.subscribed(listener, /^(sql.active_record|cache_read.*active_support)$/) do
      ActiveRecord::Base.cache do
        alloc = GC.stat(:total_allocated_objects)
        clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000 }
        start = clock.call
        scope = WorkPackage.visible(User.current).order(id: :desc)
        collection = API::V3::WorkPackages::WorkPackageCollectionRepresenter.new(
          scope, self_link: "/api/v3/work_packages", groups: [], total_sums: nil,
          page: 1, per_page: size, current_user: User.current
        )
        prepared = clock.call
        json = collection.to_json
        finish = clock.call
        allocated = GC.stat(:total_allocated_objects) - alloc
        items = JSON.parse(json).fetch("_embedded").fetch("elements")
        expected = login == "admin" ? 21999.downto(22000-size).to_a : Array.new(size) { |i| 21998 - i*2 }
        abort "Visibility mismatch" unless items.map { |e| e.fetch("id") } == expected
        abort "Forbidden title" if login != "admin" && json.include?("Restricted ")
        [finish-start, prepared-start, finish-prepared, allocated, Thread.current[:checks],
         counters["sql.active_record"], counters["cache_read.active_support"], counters["cache_read_multi.active_support"],
         Digest::SHA256.hexdigest(items.to_json)]
      end
    end
  end
  abort "Unstable output" unless rows.map(&:last).uniq.one?
  puts "PROFILE #{login} #{size} #{rows.drop(3).transpose.map { |v| v.sort[7] }.inspect}"
end
