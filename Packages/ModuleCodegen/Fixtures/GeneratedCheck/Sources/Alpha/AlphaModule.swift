import AlphaProtocol
import FeatureModuleKit

public final class AlphaModule: FeatureModule, AlphaProviding {
    public private(set) var didLoad = false
    public init() {}
    public func moduleDidLoad(context: ModuleContext) { didLoad = true }
}
