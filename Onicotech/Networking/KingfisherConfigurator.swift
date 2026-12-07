import Foundation
import Kingfisher

struct KingfisherConfigurator {
    static func configure() {
        let allowedHost = URL(string: APIClient.baseServerURL)?.host?.lowercased()
        let modifier = AnyModifier { request in
            var r = request
            if let allowedHost,
               let requestHost = r.url?.host?.lowercased(),
               requestHost == allowedHost,
               let token = TokenStorage.accessToken {
                r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
            return r
        }
        
        KingfisherManager.shared.defaultOptions = [
            .requestModifier(modifier),
            .cacheOriginalImage
        ]
    }
}
