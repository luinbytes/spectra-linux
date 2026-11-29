require "open3"
require "tmpdir"
require "yaml"

steps = YAML.load_file(File.join(__dir__, "action.yml")).fetch("runs").fetch("steps")
package = steps.find { |step| step.fetch("env", {}).key?("GPG_PRIVATE_KEY") }.fetch("run")

Dir.mktmpdir do |dir|
  Dir.mkdir(File.join(dir, "package"))
  File.write(File.join(dir, "package/docker-package.sh"), <<~'SH')
    echo "packager args ($#): $*"
    exit "$PACKAGER_STATUS"
  SH

  check = lambda do |key, passphrase, packager_status, expected_status, expected_args|
    env = { "GPG_PRIVATE_KEY" => key, "GPG_PASSPHRASE" => passphrase,
            "PACKAGER_STATUS" => packager_status.to_s }
    output, status = Open3.capture2e(env, "bash", "-eo", "pipefail", "-c", package, chdir: dir)
    raise output unless status.exitstatus == expected_status
    args = output.lines.grep(/^packager args/).map(&:rstrip)
    raise output unless args == expected_args
    raise output if key.empty? && passphrase.empty? && !output.include?("Skipping AppImage signing")
  end

  check.call("", "", 0, 0, ["packager args (0):"])
  check.call("fixture", "", 0, 1, [])
  check.call("", "fixture", 0, 1, [])
  check.call("fixture", "fixture", 0, 0, ["packager args (1): --sign"])
  check.call("fixture", "fixture", 42, 42, ["packager args (1): --sign"])
end
