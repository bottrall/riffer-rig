# frozen_string_literal: true

class Riffer::Rig::Terminal::JobCounter
  # @rbs @footer: Riffer::Rig::Terminal::Frame
  # @rbs @mutex: Mutex

  # @rbs footer: Riffer::Rig::Terminal::Frame
  # @rbs return: void
  def initialize(footer:)
    @footer = footer
    @mutex = Mutex.new
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def watch(runtime)
    runtime.on_message { refresh(runtime) }
    runtime.on_job_exit { refresh(runtime) }
    refresh(runtime)
  end

  private

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def refresh(runtime)
    @mutex.synchronize { @footer.jobs(runtime.running_job_count) }
  end
end
