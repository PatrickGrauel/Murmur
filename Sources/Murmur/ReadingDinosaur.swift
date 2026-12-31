import AppKit
import SwiftUI

/// A line drawing of a dinosaur reading a book. White lines on a dark background, black ones on a light one.
struct ReadingDinosaur: View {
    var body: some View {
        Image(nsImage: Self.image)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(.primary)
            // Drawn facing right, but it sits in the right corner and should look into the page.
            .scaleEffect(x: -1)
            .accessibilityHidden(true)
    }

    private static let image = NSImage(data: Data(svg.utf8)) ?? NSImage()

    private static let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" width="220" height="200" viewBox="4 8 220 200" fill="none" stroke="#000" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">
        <path d="M146 121C151 117 152 112 150 107C174 109 193 98 192 79C191 63 176 58 160 57C156 33 137 19 114 21C88 23 73 43 76 68C78 88 69 99 61 114C52 132 38 146 13 139C17 163 35 188 84 196"/>
        <path d="M87 28C82 19 77 16 70 15C69 24 71 31 77 39"/>
        <path d="M75 53C67 48 60 48 53 51C57 59 65 65 75 67"/>
        <path d="M72 88C62 85 55 87 49 92C55 99 60 101 66 103"/>
        <path d="M56 121C46 119 39 122 35 128C39 133 42 134 45 135"/>
        <circle cx="137" cy="55" r="13"/>
        <path d="M124 53C113 50 101 50 91 53"/>
        <circle cx="140" cy="59" r="3.6" fill="#000"/>
        <path d="M181 71L181.5 72"/>
        <path d="M151 88C162 93 174 91 181 85"/>
        <path d="M113 76L109 82M122 78L118 84"/>
        <path d="M148 128C135 117 115 114 97 118L98 168C116 164 135 167 149 178C162 167 181 163 199 167L199 117C181 114 161 117 148 128Z"/>
        <path d="M148 128L149 178"/>
        <path d="M174 131C176 137 178 138 184 139C179 142 178 144 178 150C174 146 171 145 166 147C168 142 168 140 165 135C170 136 172 135 174 131Z"/>
        <path d="M97 134C87 131 79 137 82 144C85 150 92 149 97 147"/>
        <path d="M199 134C209 131 217 137 214 144C211 150 204 149 199 147"/>
        <path d="M84 196C80 184 89 177 101 178C115 179 124 187 121 197C113 201 93 201 84 196Z"/>
        <path d="M176 197C173 187 182 178 196 178C209 178 217 186 213 196C204 201 185 201 176 197Z"/>
        <path d="M121 197L176 197"/>
        <path d="M97 190L97 196M108 190L108 196M189 190L189 196M200 190L200 196"/>
        <path d="M199 171C202 173 204 175 206 179"/>
        </svg>
        """
}
