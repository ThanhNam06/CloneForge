//
//  LCForgeClones.swift
//  CloneForge — bulk app cloning on top of LiveContainer containers.
//
//  Creates N data-isolated clones of an installed guest app in one tap:
//  each clone gets its own container folder, keychain access group and
//  display name ("Telegram 2", "Telegram 3", ...). Home-screen entries are
//  created per-clone via the existing App Clip / launch-url machinery.
//

import SwiftUI
import UIKit

struct LCForgeCloneSheet: View {
    @State var baseName: String
    @State var count: Int = 2
    @State var startAt: Int = 2
    let onDone: (String, Int, Int) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("CloneForge")) {
                    TextField("Ten goc (base name)", text: $baseName)
                        .autocorrectionDisabled()
                    Stepper("So ban sao: \(count)", value: $count, in: 1...20)
                    Stepper("Danh so tu: \(startAt)", value: $startAt, in: 2...99)
                }
                Section {
                    Text("Moi ban sao co data container + keychain group rieng, chang nhau. Vi du: \"\(baseName) \(startAt)\", \"\(baseName) \(startAt + 1)\"...")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Tao ban sao")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tao") {
                        onDone(baseName, count, startAt)
                        dismiss()
                    }
                    .disabled(baseName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

extension LCAppListViewController {
    func forgeBulkClones(_ model: LCAppModel) {
        let base = model.appInfo.displayName ?? model.appInfo.bundleIdentifier() ?? "App"
        let sheet = LCForgeCloneSheet(baseName: base) { name, count, start in
            self.performForgeClones(model, baseName: name, count: count, startAt: start)
        }
        present(UIHostingController(rootView: sheet), animated: true)
    }

    func performForgeClones(_ model: LCAppModel, baseName: String, count: Int, startAt: Int) {
        let fm = FileManager.default
        var usedGroups = Set(0..<SharedModel.keychainAccessGroupCount)
        for container in model.uiContainers {
            usedGroups.remove(container.keychainGroupId)
        }
        var existingNames = Set(model.uiContainers.map { $0.name })
        var made = 0
        var index = startAt
        let appInfo = model.appInfo

        while made < count, index < startAt + 100 {
            let name = "\(baseName) \(index)"
            index += 1
            if existingNames.contains(name) { continue }
            existingNames.insert(name)

            let folderName = NSUUID().uuidString
            let destURL: URL
            if model.uiIsShared {
                destURL = LCPath.lcGroupDataPath.appendingPathComponent(folderName)
            } else {
                destURL = LCPath.dataPath.appendingPathComponent(folderName)
            }
            do {
                try fm.createDirectory(at: destURL, withIntermediateDirectories: false)
            } catch {
                showError("Clone \"\(name)\": \(error.localizedDescription)")
                continue
            }

            DataManager.shared.model.appDataFolderNames.append(folderName)
            let container = LCContainer(folderName: folderName, name: name, isShared: model.uiIsShared)
            guard let group = usedGroups.randomElement() else {
                showError("Het keychain group trong (128).")
                break
            }
            usedGroups.remove(group)

            model.uiContainers.append(container)
            if model.uiSelectedContainer == nil {
                model.uiSelectedContainer = container
            }
            if model.uiDefaultDataFolder == nil {
                model.uiDefaultDataFolder = folderName
                appInfo.dataUUID = folderName
            }
            appInfo.containers = model.uiContainers
            container.makeLCContainerInfoPlist(appIdentifier: appInfo.bundleIdentifier()!, keychainGroupId: group)
            made += 1
        }
        if made > 0 {
            // nudge the list UI to reload container counts
            NotificationCenter.default.post(name: NSNotification.Name("LCForgeClonesCreated"), object: nil)
        }
    }
}
