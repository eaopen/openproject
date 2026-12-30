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

abort unless ActiveRecord::Base.connection.current_database == "bench" && ENV["SYNTHETIC_BENCH"] == "1"
User.current = User.find_by!(login: "admin")
wp = WorkPackage.order(:id).first!
EnabledModule.find_or_create_by!(project: wp.project, name: "activity")
Setting.journal_aggregation_time_minutes = 0
70.times do |i|
  item = WorkPackage.create!(project: wp.project, type: wp.type, author: User.current,
                             subject: "Updated item #{i}", status: wp.status, priority: wp.priority)
  item.update!(subject: "Final item #{i}")
  abort "Missing edit" unless item.journals.count >= 2
end
