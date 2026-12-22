import FolioKit
import SwiftUI

/// The website's text pages: About, Disclaimer, Privacy and Terms. The text is the web app's (`SiteInfo`); the company details
/// come from the service and are left out while empty.
struct SiteInfoScreen: View {
    enum Page: String, CaseIterable, Identifiable {
        case about = "About", disclaimer = "Disclaimer", privacy = "Privacy", terms = "Terms"

        var id: String { rawValue }

        var systemImage: String {
            switch self {
            case .about: "info.circle"
            case .disclaimer: "exclamationmark.triangle"
            case .privacy: "lock.shield"
            case .terms: "doc.text"
            }
        }

        var paragraphs: [String] {
            switch self {
            case .about: SiteInfo.about
            case .disclaimer: SiteInfo.disclaimer
            case .privacy: SiteInfo.privacy
            case .terms: SiteInfo.terms
            }
        }
    }

    let page: Page
    @Environment(AppEnvironmentModel.self) private var environment
    @State private var model: SiteInfoViewModel?

    var body: some View {
        List {
            if page == .about {
                Section {
                    Text(SiteInfo.headline).font(.title3.weight(.semibold))
                    Text(SiteInfo.intro).foregroundStyle(Theme.muted)
                }
                .listRowBackground(Theme.panel)
            }
            Section {
                ForEach(page.paragraphs, id: \.self) { Text($0) }
            }
            .listRowBackground(Theme.panel)
            if page == .about {
                Section("Why Folio Pro") {
                    ForEach(SiteInfo.points) { point in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(point.title).font(.headline)
                            Text(point.text).font(.subheadline).foregroundStyle(Theme.muted)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .listRowBackground(Theme.panel)
            }
            if let site = model?.site, !site.contactLines.isEmpty, page == .about || page == .privacy {
                Section("Contact") {
                    ForEach(site.contactLines, id: \.label) { LabeledContent($0.label, value: $0.value) }
                }
                .listRowBackground(Theme.panel)
            }
            Section {
                Text("Folio Pro is a research aid. Nothing in it is investment advice.").font(.footnote).foregroundStyle(Theme.muted)
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .navigationTitle(page.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if model == nil, let service = environment.makeSiteService() { model = SiteInfoViewModel(service: service) }
            await model?.load()
        }
    }
}
