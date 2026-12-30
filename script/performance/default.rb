# frozen_string_literal: true
# SPDX-License-Identifier: GPL-3.0-only

abort unless ActiveRecord::Base.connection.current_database == "bench"

module QueryClock
  def self.time(key)
    previous = @phase
    change(key)
    yield
  ensure
    change(previous)
  end

  def self.change(key)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000
    @times[@phase] += now - @last if @phase
    @last = now
    @phase = key
  end

  def self.instrument(klass, phase, *methods)
    klass.prepend(Module.new do
      methods.each do |name|
        define_method(name) do |*args, **kw, &block|
          QueryClock.time(phase) { super(*args, **kw, &block) }
        end
      end
    end)
  end

  def self.measure
    @times = Hash.new(0)
    json = time(:query) { yield }
    [JSON.parse(json), @times]
  end
end

QueryClock.instrument(Authorization::UserPermissibleService, :permissions,
                      :allowed_in_project?, :allowed_in_entity?, :allowed_in_any_project?,
                      :allowed_in_any_entity?, :allowed_globally?)
QueryClock.instrument(API::V3::WorkPackages::WorkPackageCollectionRepresenter, :schema, :schemas, :schema_pairs)
QueryClock.instrument(API::V3::WorkPackages::Schema::WorkPackageSchemaCollectionRepresenter,
                      :schema, :as_json, :to_json, :to_hash)

12.times do |i|
  RequestStore.clear!
  ActiveRecord::Base.connection_pool.clear_query_cache
  User.current = user = User.find_by!(login: "benchreader")
  data, phases = ActiveRecord::Base.cache do
    QueryClock.measure do
      query = Query.new_default(user:)
      params = { pageSize: "20" }.with_indifferent_access
      call = API::V3::WorkPackageCollectionFromQueryService.new(query, user).call(params)
      abort unless call.success?
      QueryClock.time(:serialization) do
        API::V3::Queries::QueryRepresenter.new(query, current_user: user, results: call.result,
                                              embed_links: true, params:).to_json
      end
    end
  end
  results = data.fetch("_embedded").fetch("results").fetch("_embedded")
  abort if results.fetch("elements").empty? || data.to_json.include?("Restricted ")
  puts "DEFAULT #{i} #{results.fetch("elements").size} #{Digest::SHA256.hexdigest(data.to_json)} #{phases.to_json}"
end
