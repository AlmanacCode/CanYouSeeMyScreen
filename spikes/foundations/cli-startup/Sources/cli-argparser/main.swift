import ArgumentParser

@main
struct CYSMS: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "cysms", subcommands: [Version.self])
    struct Version: ParsableCommand {
        func run() { print("cysms 0.0.0") }
    }
}
