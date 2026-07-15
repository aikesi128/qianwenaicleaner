//
//  SharedUI.swift
//  hello
//
//  可复用 UI：空间环、分类行、缩略图格、删除确认与清理反馈。
//

import SwiftUI
import Photos

// MARK: - 空间环

struct SpaceRingView: View {
    /// 0...1，可释放占比（相对一个「视觉上限」）
    var progress: Double
    var centerTitle: String
    var centerSubtitle: String

    var body: some View {
        ZStack {
            Circle()
                .stroke(AppTheme.ringTrack, lineWidth: 16)
            Circle()
                .trim(from: 0, to: min(max(progress, 0.02), 1))
                .stroke(
                    AngularGradient(
                        colors: [AppTheme.accent, AppTheme.accentDeep, AppTheme.warning, AppTheme.accent],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.8), value: progress)

            VStack(spacing: 6) {
                Text(centerTitle)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(AppTheme.ink)
                Text(centerSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 220, height: 220)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(centerSubtitle) \(centerTitle)")
    }
}

// MARK: - 分类入口行

struct CategoryRow: View {
    let category: CleanCategory
    var count: Int
    var bytes: Int64

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: category.systemImage)
                .font(.title2)
                .foregroundStyle(AppTheme.accent)
                .frame(width: 40, height: 40)
                .background(AppTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(category.title)
                    .font(.headline)
                    .foregroundStyle(AppTheme.ink)
                Text(category.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(count > 0 ? L10n.tr("clean.items", "\(count)") : "—")
                    .font(.subheadline.weight(.semibold))
                if bytes > 0 {
                    Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(AppTheme.warning)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - 相册缩略图

struct AssetThumbnailView: View {
    let localId: String
    var selected: Bool = false

    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    AppTheme.mist
                        .overlay { ProgressView() }
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .clipped()

            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, AppTheme.accent)
                    .padding(6)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(selected ? AppTheme.accent : .clear, lineWidth: 2)
        }
        .task(id: localId) {
            image = await PhotoLibraryService.shared.requestThumbnail(for: localId)
        }
    }
}

// MARK: - 删除确认

struct DeleteConfirmModifier: ViewModifier {
    @Binding var isPresented: Bool
    let count: Int
    let bytes: Int64
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                L10n.tr("clean.confirm_title", "\(count)"),
                isPresented: $isPresented,
                titleVisibility: .visible
            ) {
                Button(
                    L10n.tr("clean.confirm_action", ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)),
                    role: .destructive
                ) {
                    onConfirm()
                }
                Button(L10n.tr("clean.cancel"), role: .cancel) {}
            } message: {
                Text(L10n.tr("clean.confirm_message"))
            }
    }
}

extension View {
    func deleteConfirm(
        isPresented: Binding<Bool>,
        count: Int,
        bytes: Int64,
        onConfirm: @escaping () -> Void
    ) -> some View {
        modifier(DeleteConfirmModifier(isPresented: isPresented, count: count, bytes: bytes, onConfirm: onConfirm))
    }
}

// MARK: - 清理完成反馈（由 AppState 负责约 2s 自动消失，也可点「好」提前关闭）

struct CleanupBanner: View {
    let bytes: Int64
    var onDismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "sparkles")
                .foregroundStyle(AppTheme.accent)
            Text(L10n.tr("clean.freed", ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)))
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button(L10n.tr("common.good"), action: onDismiss)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(AppTheme.accent)
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .padding()
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - 空态

struct EmptyHint: View {
    let text: String
    var body: some View {
        ContentUnavailableView {
            Label(L10n.tr("clean.empty_title"), systemImage: "tray")
        } description: {
            Text(text)
        }
    }
}
