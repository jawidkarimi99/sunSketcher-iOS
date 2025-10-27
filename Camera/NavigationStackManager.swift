//
//  NavigationStackManager.swift
//  sunSketcher-iOS
//
//  Created by Ahmad Jawid Karimi  on 10/21/25.
//

import SwiftUI
import Combine

final class NavigationStackManager: ObservableObject {
    @Published var path: [String] = []
}
