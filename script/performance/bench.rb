# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
# Copyright (C) 2006-2013 Jean-Philippe Lang
# Copyright (C) 2010-2013 the ChiliProject Team
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

abort unless ActiveRecord::Base.connection.current_database == "bench"
User.current = User.find_by!(login: "admin")
def measure(name)
  rows = 6.times.map do
    sql = 0
    listener = lambda do |*args|
      payload = args.last
      sql += 1 unless payload[:cached] || payload[:name] == "SCHEMA"
    end
    result = nil
    elapsed = Benchmark.realtime do
      ActiveSupport::Notifications.subscribed(listener, "sql.active_record") do
        ActiveRecord::Base.connection_pool.clear_query_cache
        ActiveRecord::Base.cache do
          User.current = User.find_by!(login: "admin")
          result = yield
        end
      end
    end
    [elapsed * 1000, sql, result]
  end
  abort "FAIL unstable results" unless rows.map(&:last).uniq.one?
  puts "RESULT #{name} #{JSON.generate(ms: rows.drop(1).map { |r| r[0].round }, sql: rows.drop(1).map(&:second), data: rows.last.last)}"
end

[20, 100].each do |size|
  measure("list#{size}") do
    scope = WorkPackage.visible(User.current).order(:id)
    json = API::V3::WorkPackages::WorkPackageCollectionRepresenter.new(
      scope, self_link: "/api/v3/work_packages", groups: [], total_sums: nil,
      page: 1, per_page: size, current_user: User.current
    ).to_json
    elements = JSON.parse(json).fetch("_embedded").fetch("elements")
    abort "FAIL page size" unless elements.size == size
    Digest::SHA256.hexdigest(elements.map { |e| e.values_at("id", "subject", "_links") }.to_json)
  end
end

finish = User.current.today + 1.day
measure("activity") do
  events = Activities::Fetcher.new(User.current).events(from: (finish - 7.days).to_datetime, to: finish.to_datetime)
  html = ApplicationController.render(Activities::DaysComponent.new(events:, activity_page: "all"), layout: false)
  abort "FAIL empty activity" unless html.include?("Final item") && events.size >= 140
  abort "FAIL missing details" unless html.scan('class="op-activity-list--item-detail"').size >= 70
  details = html.scan(%r{<li class="op-activity-list--item-detail">(.*?)</li>}m).flatten
  text = details.map { |detail| detail.gsub(/<[^>]*>/, "").squish }
  [events.size, Digest::SHA256.hexdigest(text.to_json)]
end
