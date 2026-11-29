require "fileutils"
require_relative "../preview_binary_uploader"

# 終了コードとログ内容が食い違う場合にも、終了ステータスと秘密鍵の破棄を確認する。
Dir.mktmpdir("wondaywall-upload-test-") do |test_dir|
  executable = File.join(test_dir, "xcrun")
  report_path = File.join(test_dir, "report.json")
  File.write(executable, <<~'SH')
    #!/bin/sh
    {
      printf '%s\n' "$API_PRIVATE_KEYS_DIR"
      /usr/bin/stat -f '%Lp' "$API_PRIVATE_KEYS_DIR/AuthKey_TESTKEY.p8"
      /bin/cat "$API_PRIVATE_KEYS_DIR/AuthKey_TESTKEY.p8"
      printf '\n'
      printf '%s\n' "$@"
    } > "$WONDAYWALL_UPLOAD_TEST_REPORT"
    printf '%s\n' "$WONDAYWALL_UPLOAD_TEST_OUTPUT"
    exit "$WONDAYWALL_UPLOAD_TEST_EXIT"
  SH
  FileUtils.chmod(0o755, executable)

  original_env = ENV.to_h
  begin
    ENV["PATH"] = test_dir + File::PATH_SEPARATOR + ENV.fetch("PATH")
    ENV["WONDAYWALL_UPLOAD_TEST_REPORT"] = report_path
    ipa_path = File.join(test_dir, "preview build.ipa")
    api_key = { key_id: "TESTKEY", issuer_id: "TESTISSUER", key: "test-private-key" }

    [[0, "ERROR: diagnostic output"], [17, "UPLOAD SUCCEEDED with no errors"]].each do |exit_code, output|
      ENV["WONDAYWALL_UPLOAD_TEST_EXIT"] = exit_code.to_s
      ENV["WONDAYWALL_UPLOAD_TEST_OUTPUT"] = output
      stdout, _, status = PreviewBinaryUploader.upload(ipa_path: ipa_path, api_key: api_key)
      key_dir, mode, key, *args = File.readlines(report_path, chomp: true)

      raise "終了コードが保持されていません" unless status.exitstatus == exit_code
      raise "ログが保持されていません" unless stdout.include?(output)
      expected_args = ["altool", "--upload-app", "--apiKey", "TESTKEY", "--apiIssuer", "TESTISSUER", "-t", "ios", "-f", ipa_path]
      raise "引数が分割されています" unless args == expected_args
      raise "秘密鍵の内容が不正です" unless key == "test-private-key"
      raise "秘密鍵の権限が不正です" unless mode == "600"
      raise "秘密鍵が破棄されていません" if File.exist?(key_dir)
    end
  ensure
    ENV.replace(original_env)
  end
end

puts "Preview binary uploader checks passed"
