//
//  QuickTextViewController.swift
//
//
//  Created by Codex on 2026/5/4.
//

import HamsterUIKit
import SwiftUI
import UIKit

class QuickTextViewController: NibLessViewController {
  override func loadView() {
    view = UIView()
    title = "快捷输入"
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let host = UIHostingController(rootView: QuickTextRootView())
    addChild(host)
    host.view.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(host.view)
    NSLayoutConstraint.activate([
      host.view.topAnchor.constraint(equalTo: view.topAnchor),
      host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
    ])
    host.didMove(toParent: self)
  }
}
