# frozen_string_literal: true

require "fileutils"
require "logger"

module Automation
  class Logger < ::Logger
    def self.build
      path = log_path
      return fallback unless path

      FileUtils.mkdir_p(File.dirname(path))
      io = File.open(path, "a")
      io.sync = true
      new(io)
    end

    def self.log_path
      return unless defined?(Rails) && Rails.respond_to?(:root) && Rails.root && Rails.respond_to?(:env)

      Rails.root.join("log", "rails-automation_#{Rails.env}.log").to_s
    end

    def initialize(io)
      super
      self.level = INFO
      self.formatter = method(:format_log)
    end

    def self.fallback
      if defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger
        Rails.logger
      else
        ::Logger.new($stdout)
      end
    end
    private_class_method :fallback

    private

    def format_log(_severity, datetime, _progname, message)
      "#{datetime.strftime('%Y-%m-%d %H:%M:%S')} #{message}\n"
    end
  end
end
