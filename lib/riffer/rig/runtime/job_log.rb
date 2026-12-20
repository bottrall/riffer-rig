# frozen_string_literal: true

class Riffer::Rig::Runtime::JobLog
  MAX_BYTES = 10_000_000 #: Integer

  KEEP_BYTES = MAX_BYTES / 2 #: Integer

  CHUNK_BYTES = 65_536 #: Integer

  DROPPED = "[earlier output dropped to keep this file under #{MAX_BYTES} bytes]\n".freeze #: String

  # @rbs @output: IO
  # @rbs @path: String
  # @rbs @mutex: Mutex
  # @rbs @dropped: Integer
  # @rbs @copier: Thread

  # @rbs output: IO
  # @rbs path: String
  # @rbs return: void
  def initialize(output, path)
    @output = output
    @path = path
    @mutex = Mutex.new
    @dropped = 0
    file = File.new(path, 'a+b', 0o600)
    file.sync = true
    @copier = Thread.new { copy(file) }
  end

  # @rbs offset: Integer
  # @rbs limit: Integer
  # @rbs return: [String, Integer]
  def read(offset, limit)
    @mutex.synchronize do
      position = file_position(offset)
      size = File.size?(@path).to_i
      output = slice(limit, position)
      consumed_to = [position + output.bytesize, size].max
      [output, [written_offset(consumed_to), offset].max]
    end
  end

  # @rbs limit: Integer
  # @rbs return: String
  def tail(limit)
    @mutex.synchronize { slice(limit, [File.size?(@path).to_i - limit, 0].max) }
  end

  # @rbs timeout: Float
  # @rbs return: void
  def drain(timeout)
    @copier.join(timeout)
  end

  # @rbs return: void
  def close
    @output.close
    @copier.join
  end

  private

  # @rbs file: File
  # @rbs return: void
  def copy(file)
    while (chunk = next_chunk)
      compact(file) if file.size + chunk.bytesize > MAX_BYTES
      file.write(chunk)
    end
  ensure
    @output.close
    file.close
  end

  # @rbs return: String?
  def next_chunk
    @output.readpartial(CHUNK_BYTES)
  rescue IOError
    nil
  end

  # @rbs file: File
  # @rbs return: void
  def compact(file)
    cut = file.size - KEEP_BYTES
    kept = file.pread(KEEP_BYTES, cut)
    @mutex.synchronize do
      @dropped += cut - marker_bytes
      file.truncate(0)
      file.write(DROPPED, kept)
    end
  end

  # @rbs offset: Integer
  # @rbs return: Integer
  def file_position(offset)
    offset < @dropped ? 0 : marker_bytes + offset - @dropped
  end

  # @rbs position: Integer
  # @rbs return: Integer
  def written_offset(position)
    @dropped - marker_bytes + position
  end

  # @rbs return: Integer
  def marker_bytes
    @dropped.zero? ? 0 : DROPPED.bytesize
  end

  # @rbs limit: Integer
  # @rbs position: Integer
  # @rbs return: String
  def slice(limit, position)
    read = begin
      File.read(@path, limit, position)
    rescue Errno::ENOENT
      nil
    end
    (read || +'').force_encoding(Encoding.default_external)
  end
end
