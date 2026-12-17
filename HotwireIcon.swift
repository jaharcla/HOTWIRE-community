import SwiftUI
import UIKit

@MainActor
private let iconCache=NSCache<NSString,UIImage>()

@MainActor
func hotwireIcon(_ name:String) -> Image {
    if let cached=iconCache.object(forKey:name as NSString) { return Image(uiImage:cached) }
    if let url=Bundle.module.url(forResource:name,withExtension:"png",subdirectory:"Icons"),
       let image=UIImage(contentsOfFile:url.path) {
        iconCache.setObject(image,forKey:name as NSString)
        return Image(uiImage:image)
    }
    return Image(systemName:"questionmark")
}
