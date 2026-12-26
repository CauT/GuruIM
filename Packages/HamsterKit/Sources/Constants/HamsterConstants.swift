//
//  HamsterConstants.swift
//
//
//  Created by morse on 2023/7/3.
//

import Foundation

/// Hamster 应用常量
public enum HamsterConstants {
  /// AppGroup ID
  public static let appGroupName = "group.com.desgemini.guru"

  /// iCloud ID
  public static let iCloudID = "iCloud.com.desgemini.guru"

  /// keyboard Bundle ID
  public static let keyboardBundleID = "com.desgemini.guru.keyboard"

  /// APP Bundle ID
  public static let appBundleID = "com.desgemini.guru"

  /// 跳转至系统添加键盘URL
  public static let addKeyboardPath = "app-settings:root=General&path=Keyboard/KEYBOARDS"

  // MARK: 与Squirrel.app保持一致

  /// RIME 预先构建的数据目录中
  public static let rimeSharedSupportPathName = "SharedSupport"

  /// RIME UserData目录
  public static let rimeUserPathName = "Rime"

  /// RIME 内置输入方案及配置zip包
  public static let inputSchemaZipFile = "SharedSupport.zip"

  /// 仓内置方案 zip 包
  public static let userDataZipFile = "rime-ice.zip"

  /// APP URL
  /// 注意: 此值需要与info.plist中的参数保持一致
  public static let appURL = "hamster://com.desgemini.guru"

  // MARK: - Runtime Feature Gates
  // 运行时功能开关：保留硬开关，便于回滚或单独测量。

  /// 易错键候选：开启后在候选刷新时额外查询纠错候选。
  public static let isFuzzyKeyCorrectionCandidatesEnabled = false

  /// 键盘弹起后的剪贴板扫描、自动洞察、智能调频延迟任务。
  public static let isKeyboardStartupCollectionWorkEnabled = false

  /// 纠错 CSV 采集功能是否可用；实际采集仍可由用户设置开关控制。
  public static let isTypingCorrectionCollectionEnabled = false

  /// 纠错 CSV 默认采集。
  public static let isTypingCorrectionCollectionEnabledByDefault = false

  /// 键盘按键浅色模式旧白色选中/按下态。
  public static let isWhiteSelectedStateEnabled = true

  /// 基于纠错采集样本的按键响应多边形。
  public static let isAdaptiveTouchPolygonsEnabled = false

  /// Now Guru: 用户最近一次选择的来源 App
  public static let guruLastSelectedSourceAppKey = "guru_last_selected_source_app"

  /// Now Guru: 来源 App 缩写与全称映射表
  public static let guruSourceAppMappingsKey = "guru_source_app_mappings"

  // MARK: - Google Drive OAuth
  // 在 https://console.cloud.google.com/ 创建 iOS 类型 OAuth 2.0 Client
  // Bundle ID: com.donglingyong.Hamster
  // 填入后需在 Hamster/Info.plist 的 CFBundleURLTypes 中添加 googleRedirectScheme 作为 URL Scheme
  public static let googleOAuthClientID = "YOUR_CLIENT_ID.apps.googleusercontent.com"
  // 反转 client ID: com.googleusercontent.apps.YOUR_CLIENT_ID
  public static let googleRedirectScheme = "com.googleusercontent.apps.YOUR_CLIENT_ID"
}
