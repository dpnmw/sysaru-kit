# frozen_string_literal: true

Fabricator(:sk_broadcast, class_name: "SysaruKit::Broadcast") do
  room_id { Fabricate(:voice_room).id }
  egress_id { sequence(:sk_egress_id) { |i| "EG_#{i}" } }
  layout "speaker"
  access_key { SecureRandom.urlsafe_base64(24) }
  started_at { Time.zone.now }
  rtmp_urls_json { ["rtmp://a.rtmp.youtube.com/live2/key"].to_json }
end
