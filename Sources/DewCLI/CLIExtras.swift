import Foundation

/// What the private repository adds to `dew` (`Private/`, docs/public-repo.md): connecting AI agents to Dew and the MCP
/// server. Found by name at run time (`cliExtras`); the public repository's `dew` has none.
@MainActor
protocol DewCLIExtras: AnyObject {
  init()
  /// Lines the usage lists under the tool's own commands.
  var usageLines: String { get }
  /// Where the switch that lets `dew` drive Dew is, as the tool's messages name it.
  var switchPlace: String { get }
  /// What that switch lets in, as the tool's messages say it.
  var allowed: String { get }
  /// Runs one of its commands here, in the tool; false for one it doesn't have, which goes to the app as usual.
  func run(_ command: String) -> Bool
}

@MainActor let cliExtras: (any DewCLIExtras)? = (NSClassFromString("DewCLIPrivateExtras") as? any DewCLIExtras.Type)?.init()

/// Where the switch is: Settings › Advanced in the public build, Settings › AI with Dew Agent.
@MainActor var switchPlace: String { cliExtras?.switchPlace ?? "Settings › Advanced › \"Let agents control Dew\"" }
