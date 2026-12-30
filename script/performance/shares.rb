# frozen_string_literal: true
# SPDX-License-Identifier: GPL-3.0-only

abort unless ActiveRecord::Base.connection.current_database == "bench"
def check_access(ids)
  RequestStore.clear!
  User.current = User.find_by!(login: "benchreader")
  scope = WorkPackage.visible(User.current).where(id: [10000, 10001, 10002, 10003]).order(:id)
  json = API::V3::WorkPackages::WorkPackageCollectionRepresenter.new(
    scope, self_link: "/api/v3/work_packages", groups: [], total_sums: nil,
    page: 1, per_page: 20, current_user: User.current
  ).to_json
  items = JSON.parse(json).fetch("_embedded").fetch("elements")
  abort "Unexpected membership" unless items.map { |e| e.fetch("id") } == ids
  abort "Unauthorized action" if items.any? { |e| e.fetch("_links").key?("delete") }
  puts "SHARE #{ids} #{Digest::SHA256.hexdigest(items.to_json)}"
end

ActiveRecord::Base.transaction do
  check_access([10000, 10002])
  reader = User.current
  User.current = User.find_by!(login: "admin")
  item = WorkPackage.find(10001)
  member = Member.create!(principal: reader, project: item.project, entity: item,
                          roles: [Role.find_by!(name: "Work package viewer")])
  check_access([10000, 10001, 10002])
  User.current = User.find_by!(login: "admin")
  member.destroy!
  check_access([10000, 10002])
  raise ActiveRecord::Rollback
end
