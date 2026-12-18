import SwiftUI

struct Backdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                .init(0, 0), .init(0.5, 0), .init(1, 0),
                .init(0, 0.52), .init(0.46, 0.42), .init(1, 0.5),
                .init(0, 1), .init(0.55, 1), .init(1, 1),
            ],
            colors: colorScheme == .dark ? dark : light
        )
        .ignoresSafeArea()
    }

    private var light: [Color] {
        [
            Color(red: 0.98, green: 0.86, blue: 0.72),
            Color(red: 0.99, green: 0.93, blue: 0.84),
            Color(red: 0.86, green: 0.80, blue: 0.96),
            Color(red: 0.94, green: 0.74, blue: 0.68),
            Color(red: 0.99, green: 0.88, blue: 0.78),
            Color(red: 0.72, green: 0.82, blue: 0.96),
            Color(red: 0.78, green: 0.70, blue: 0.90),
            Color(red: 0.96, green: 0.80, blue: 0.70),
            Color(red: 0.70, green: 0.78, blue: 0.92),
        ]
    }

    private var dark: [Color] {
        [
            Color(red: 0.12, green: 0.08, blue: 0.18),
            Color(red: 0.20, green: 0.10, blue: 0.16),
            Color(red: 0.10, green: 0.14, blue: 0.28),
            Color(red: 0.18, green: 0.08, blue: 0.14),
            Color(red: 0.16, green: 0.12, blue: 0.22),
            Color(red: 0.08, green: 0.16, blue: 0.28),
            Color(red: 0.08, green: 0.08, blue: 0.16),
            Color(red: 0.22, green: 0.12, blue: 0.14),
            Color(red: 0.06, green: 0.10, blue: 0.20),
        ]
    }
}
