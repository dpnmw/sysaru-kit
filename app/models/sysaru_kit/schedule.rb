# frozen_string_literal: true

module SysaruKit
  # One optional scheduled start per room. The broadcast page renders a
  # countdown until starts_at; the admin streams tab and the app snapshot
  # both surface it. It never starts anything by itself.
  class Schedule < ActiveRecord::Base
    self.table_name = "sk_schedules"

    validates :room_id, presence: true, uniqueness: true
    validates :starts_at, presence: true

    scope :upcoming, -> { where("starts_at > ?", Time.zone.now) }
  end
end
