import BetaProtocol
import FeatureModuleKit

public final class BetaModule: SessionModule, BetaProviding {
    public private(set) var didLoad = false
    public private(set) var sessionNames: [String] = []
    public init() {}
    public func moduleDidLoad(context: ModuleContext) { didLoad = true }
    public func sessionDidBegin(_ id: SessionIdentifier) { sessionNames.append(id.rawValue) }
}
