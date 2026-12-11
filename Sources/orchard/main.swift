import Foundation

do {
  try FileHandle.standardOutput.write(run(Array(CommandLine.arguments.dropFirst())))
} catch {
  let error = error as? OrchardError
    ?? OrchardError(code: .failed, message: error.localizedDescription, hint: nil)
  FileHandle.standardError.write(error.jsonLine())
  exit(error.code.exitCode)
}
