import Foundation

struct APIResponse<T: Codable>: Codable {
    let data: T?
    let message: String?
    let error: String?
    
    var errorMessage: String? {
        if let message, !message.isEmpty { return message }
        if let error, !error.isEmpty { return error }
        return nil
    }
}
