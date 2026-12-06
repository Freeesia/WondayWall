require "open3"
require "tmpdir"

module PreviewBinaryUploader
  # altool のログを解釈せず、呼び出し元へ標準出力・標準エラー・終了ステータスを返す。
  def self.upload(ipa_path:, api_key:)
    Dir.mktmpdir("wondaywall-upload-") do |key_dir|
      key_path = File.join(key_dir, "AuthKey_#{api_key.fetch(:key_id)}.p8")
      File.open(key_path, "w", 0o600) { |file| file.write(api_key.fetch(:key)) }

      Open3.capture3(
        { "API_PRIVATE_KEYS_DIR" => key_dir },
        "xcrun", "altool", "--upload-app",
        "--apiKey", api_key.fetch(:key_id),
        "--apiIssuer", api_key.fetch(:issuer_id),
        "-t", "ios", "-f", ipa_path
      )
    end
  end
end
