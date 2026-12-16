# frozen_string_literal: true

require "automation/version"
require "automation/config"
require "automation/logger"
require "automation/engine"

module Automation
  class << self
    def config
      @config ||= Config.new
    end

    def configure
      yield config
    end

    def reset_config!
      @config = Config.new
      @logger = nil
    end

    def each_tenant(&block)
      config.each_tenant(&block)
    end

    def report_error(message, error = nil)
      config.report_error(message, error)
    end

    def log_path
      Automation::Logger.log_path
    end

    def logger
      @logger ||= Automation::Logger.build
    end

    def logger=(value)
      @logger = value
    end

    def log(message, level: :info)
      logger.public_send(level, message)
      return if defined?(Rails) && Rails.env.test?

      $stdout.puts(message)
      $stdout.flush
    end
  end
end
