# frozen_string_literal: true
# SPDX-License-Identifier: GPL-3.0-only

abort "Synthetic bench only" unless ENV.fetch("DATABASE_URL").end_with?("/bench")
require "/tmp/waitprobe"

module PoolEnqueue
  def <<(job)
    job.instance_variable_set(:@bench_start, Process.clock_gettime(Process::CLOCK_MONOTONIC)) if job.is_a?(Puma::Client)
    super
  end
end

module PoolStart
  def process_client(processor, client)
    started = client.instance_variable_get(:@bench_start)
    Thread.current[:bench_queue] = started && (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000
    super
  end
end

module Checkout
  def checkout(...)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    super
  ensure
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    Thread.current[:bench_checkout] = Thread.current[:bench_checkout].to_f + elapsed * 1000
  end
end

Puma::ThreadPool.prepend(PoolEnqueue)
Puma::Server.prepend(PoolStart)
ActiveRecord::ConnectionAdapters::ConnectionPool.prepend(Checkout)

class Probe
  def initialize(app)
    @app = app
  end

  def call(env)
    queue = Thread.current[:bench_queue]
    Thread.current[:bench_queue] = nil
    Thread.current[:bench_checkout] = 0
    return @app.call(env) unless %w[/work_packages /api/v3/queries/default].include?(env["PATH_INFO"])

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    cpu = Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID)
    wait = BenchWait.ns
    result = @app.call(env)
    measurements = [(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000,
                    (Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID) - cpu) * 1000,
                    (BenchWait.ns - wait) / 1e6, Thread.current[:bench_checkout], queue.to_f]
    state = ActiveRecord::Base.connection_pool.stat.values_at(:busy, :waiting)
    warn ["BENCH", Process.pid, env["PATH_INFO"], *measurements.map { |v| v.round(2) }, *state].join(" ")
    result
  end
end
