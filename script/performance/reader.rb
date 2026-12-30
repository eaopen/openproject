# SPDX-License-Identifier: GPL-3.0-only
abort unless ActiveRecord::Base.connection.current_database == "bench" && WorkPackage.count > 12000
User.current = User.find_by!(login: "admin")
suffix = ENV.fetch("BENCH_READER_SUFFIX", "")
abort unless ["", "2", "3"].include?(suffix)
user = User.find_or_initialize_by(login: "benchreader#{suffix}")
user.firstname = "Benchmark"
user.lastname = "Reader"
user.mail = "reader#{suffix}@example.org"
user.status = User.current.status
user.password = user.password_confirmation = ENV.fetch("BENCH_PASSWORD")
user.force_password_change = false
user.save!
Member.create!(principal: user, project: Project.find(1), roles: [Role.find_by!(name: "Reader")]) unless user.members.exists?(project_id: 1)
EnabledModule.find_or_create_by!(project_id: 2, name: "activity")
User.current = user
abort unless !user.admin? && WorkPackage.visible(user).exists?(10000) && !WorkPackage.visible(user).exists?(10001)
puts "Reader ready"
