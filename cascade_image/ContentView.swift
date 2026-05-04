import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var viewModel: GenerationViewModel

    var body: some View {
        HSplitView {
            historySidebar
                .frame(minWidth: 160, idealWidth: 200, maxWidth: 280)

            MainGenerationView(viewModel: viewModel)
                .frame(minWidth: 500)

            if viewModel.selectedWorkflow.hasStyleSelector {
                styleSidebar
                    .frame(minWidth: 160, idealWidth: 200, maxWidth: 260)
            }
        }
    }

    private var historySidebar: some View {
        VStack(spacing: 0) {
            Text("历史记录")
                .font(.headline)
                .padding(.vertical, 8)

            if viewModel.generatedImages.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 28))
                        .foregroundColor(Color.gray.opacity(0.3))
                    Text("暂无记录")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.generatedImages) { image in
                            historyImageRow(image)
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
    
    private func saveHistoryImage(_ image: GeneratedImage) {
        guard let tiffData = image.image?.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "cascade_\(Int(Date().timeIntervalSince1970)).png"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        try? pngData.write(to: url)
    }

    private func historyImageRow(_ image: GeneratedImage) -> some View {
        HStack(spacing: 8) {
            Button {
                viewModel.currentImage = image.image
                if viewModel.selectedWorkflow == .upscaleFast {
                    viewModel.selectedHistoryImage = image
                    viewModel.userUploadedImageData = nil
                    viewModel.userUploadedImageFilename = nil
                } else {
                    viewModel.selectedHistoryImage = nil
                }
            } label: {
                if let nsImage = image.image {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 60, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(
                                    (viewModel.currentImage == image.image ||
                                     viewModel.selectedHistoryImage?.id == image.id)
                                    ? Color.accentColor : Color.clear,
                                    lineWidth: 2
                                )
                        )
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 60, height: 60)
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                Text(image.prompt)
                    .font(.caption)
                    .lineLimit(2)
                    .foregroundColor(.primary)

                HStack(spacing: 4) {
                    Text(image.workflowType.displayName)
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .foregroundColor(.accentColor)

                    Spacer()

                    if let nsImage = image.image {
                        Text("\(Int(nsImage.size.width))×\(Int(nsImage.size.height))")
                            .font(.system(size: 8))
                            .foregroundColor(.secondary)
                    }
                }

                HStack(spacing: 6) {
                    Button {
                        saveHistoryImage(image)
                    } label: {
                        Label("下载", systemImage: "arrow.down.circle")
                            .font(.system(size: 10))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.blue.opacity(0.1)))
                            .foregroundColor(.blue)
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Button {
                            viewModel.selectedWorkflow = .upscaleFast
                            viewModel.selectedHistoryImage = image
                            viewModel.userUploadedImageData = nil
                        } label: {
                            Label("SD 4x 放大", systemImage: "bolt.fill")
                        }
                    } label: {
                        Label("放大", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.orange.opacity(0.1)))
                            .foregroundColor(.orange)
                    }
                    .menuStyle(.borderedButton)
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.gray.opacity(0.08), lineWidth: 0.5)
        )
    }

    private var styleSidebar: some View {
        StyleSelectorView(selectedStyles: Binding(
            get: { viewModel.selectedStyles },
            set: { viewModel.selectedStyles = $0 }
        ))
    }
}

struct StyleSelectorView: View {
    @Binding var selectedStyles: Set<String>
    @State private var expandedCategories: Set<String> = ["摄影风格", "艺术风格", "绘画风格", "MJ特色风格", "古典大师", "光线氛围", "色彩风格", "构图视角"]

    private let styleCategories: [(String, [StyleItem])] = [
        ("摄影风格", [
            StyleItem(id: "photographic", name: "摄影写实", prompt: "(photorealistic:1.3), (hyperrealistic:1.3), (raw photo:1.2), 8k uhd, dslr, high fidelity, sharp focus, natural lighting, lifelike, detailed skin texture"),
            StyleItem(id: "cinematic", name: "电影感", prompt: "(cinematic:1.4), (movie still:1.3), (film grain:1.2), anamorphic lens flare, dramatic cinematic lighting, 35mm film, color grading, IMAX quality"),
            StyleItem(id: "portrait", name: "人像摄影", prompt: "(portrait photography:1.3), (bokeh:1.3), (shallow DOF:1.2), 85mm lens, professional headshot, soft background blur, catchlights in eyes, sharp eyes"),
            StyleItem(id: "landscape-photo", name: "风景摄影", prompt: "(landscape photography:1.3), (epic scenery:1.2), wide angle, golden hour light, dramatic clouds, national geographic style, breathtaking vista"),
            StyleItem(id: "macro", name: "微距特写", prompt: "(macro photography:1.4), (extreme close-up:1.3), (shallow DOF:1.2), 100mm macro lens, incredible detail, water droplets, texture visible, razor thin focus plane"),
            StyleItem(id: "street-photo", name: "街头摄影", prompt: "(street photography:1.3), (candid:1.2), documentary style, urban environment, natural moment, street life, 35mm documentary, authentic unposed moment"),
            StyleItem(id: "fashion-photo", name: "时尚摄影", prompt: "(fashion photography:1.4), (vogue editorial:1.3), high fashion shoot, studio lighting, vogue aesthetic, fashion magazine cover, glamorous pose, designer clothing, professional fashion photography"),
            StyleItem(id: "underwater", name: "水下摄影", prompt: "(underwater photography:1.4), (submerged scene:1.3), underwater lighting, caustic light patterns, bubbles, blue-green tones, ocean depths, raytraced water, aquatic atmosphere, submerged beauty"),
        ]),
        ("艺术风格", [
            StyleItem(id: "anime", name: "动漫", prompt: "(anime style:1.4), (anime illustration:1.3), cel shading, vibrant anime colors, clean line art, makoto shinkai style, detailed anime background, vivid saturation"),
            StyleItem(id: "dark-art", name: "暗黑艺术", prompt: "(dark art:1.4), (gothic:1.3), (moody:1.2), ominous atmosphere, dark fantasy, shadows and darkness, gothic architecture, eerie mood, haunting beauty"),
            StyleItem(id: "abstract", name: "抽象", prompt: "(abstract art:1.4), (non-representational:1.3), geometric abstraction, bold color fields, abstract expressionism, dynamic composition, kandinsky inspired"),
            StyleItem(id: "3d-render", name: "3D 渲染", prompt: "(3D render:1.4), (octane render:1.3), (ray tracing:1.2), unreal engine 5, volumetric lighting, PBR materials, CGI quality, hyperdetailed 3D"),
            StyleItem(id: "pixel-art", name: "像素风", prompt: "(pixel art:1.4), (16-bit:1.3), retro game aesthetic, pixel perfect, limited color palette, snes era graphics, indie game art, crisp pixels"),
            StyleItem(id: "isometric", name: "等距视角", prompt: "(isometric art:1.4), (isometric view:1.3), miniature world, diorama style, clean isometric lines, simcity aesthetic, toy-like precision"),
            StyleItem(id: "origami", name: "折纸艺术", prompt: "(origami art:1.4), (paper folding:1.3), white paper texture, crisp folded edges, geometric paper shapes, paper craft, minimalist paper sculpture"),
            StyleItem(id: "papercut", name: "剪纸艺术", prompt: "(paper cut art:1.4), (layered paper:1.3), intricate silhouette cutouts, shadow depth between layers, chinese papercut style, traditional folk art"),
            StyleItem(id: "stained-glass", name: "彩色玻璃", prompt: "(stained glass:1.4), (translucent colored glass:1.3), lead outlines, luminous glow through glass, church window aesthetic, vibrant glass colors, radiant luminescence"),
            StyleItem(id: "mosaic", name: "马赛克拼贴", prompt: "(mosaic art:1.4), small tile fragments, colorful tesserae, decorative mosaic pattern, ancient roman mosaic style, byzantine mosaic art"),
            StyleItem(id: "graffiti", name: "涂鸦艺术", prompt: "(graffiti art:1.4), (street art:1.3), spray paint on brick wall, urban graffiti, bold tags, vibrant spray colors, aerosol paint texture, street mural, underground art scene, rebel aesthetic, painted on concrete wall"),
            StyleItem(id: "pop-art", name: "波普艺术", prompt: "(pop art:1.4), (andy warhol style:1.3), bold primary colors, halftone dots pattern, comic book aesthetic, commercial art style, screen print look, mass culture imagery, vibrant pop colors, ben-day dots"),
            StyleItem(id: "surrealism", name: "超现实主义", prompt: "(surrealism:1.4), (salvador dali:1.3), dreamlike surreal, impossible geometry, melting clocks, bizarre juxtapositions, subconscious imagery, fantastical reality, mind-bending visuals, dream logic"),
            StyleItem(id: "steampunk", name: "蒸汽朋克", prompt: "(steampunk:1.4), (victorian futurism:1.3), brass gears and cogs, steam-powered machinery, victorian era aesthetics, copper pipes, clockwork mechanisms, industrial revolution fantasy, ornate metalwork, goggles and leather"),
            StyleItem(id: "cyberpunk", name: "赛博朋克", prompt: "(cyberpunk:1.4), (high-tech low-life:1.3), neon-lit dystopia, cybernetic implants, holographic advertisements, rain-slicked streets, chrome and rust, futuristic slums, tech-noir atmosphere, blade runner cityscape"),
            StyleItem(id: "fantasy-art", name: "奇幻艺术", prompt: "(fantasy art:1.4), (epic fantasy:1.3), dnd illustration style, magic glowing effects, mythical creatures, enchanted forest, spell effects, fantasy book cover art, mystical atmosphere, legendary beings"),
            StyleItem(id: "sci-fi-art", name: "科幻艺术", prompt: "(sci-fi art:1.4), (science fiction:1.3), futuristic technology, spaceship interior, alien worlds, holographic displays, advanced machinery, space opera aesthetic, hard sci-fi detailing, futuristic cityscape"),
        ]),
        ("绘画风格", [
            StyleItem(id: "watercolor", name: "水彩", prompt: "(watercolor painting:1.4), (soft edges:1.3), wet on wet technique, translucent watercolor washes, paper texture showing through, artistic splatters, flowing pigments"),
            StyleItem(id: "oil-painting", name: "油画", prompt: "(oil painting:1.4), (thick impasto:1.3), rich oil colors, canvas texture visible, palette knife strokes, classical oil technique, museum quality painting"),
            StyleItem(id: "pencil", name: "铅笔素描", prompt: "(pencil drawing:1.4), (graphite sketch:1.3), cross-hatching shading, monochrome pencil, detailed graphite work, fine pencil lines, tonal shading, sketchbook page"),
            StyleItem(id: "digital-art", name: "数字艺术", prompt: "(digital artwork:1.4), (artstation trending:1.3), highly detailed digital illustration, concept art quality, smooth digital gradients, polished render"),
            StyleItem(id: "ink-wash", name: "水墨画", prompt: "(chinese ink wash:1.4), (sumi-e:1.3), minimalist ink painting, flowing black ink, zen aesthetics, negative space, calligraphic lines, wabi-sabi beauty"),
            StyleItem(id: "pastel", name: "粉彩画", prompt: "(pastel drawing:1.4), (soft pastel:1.3), chalky pastel texture, gentle blending, soft muted tones, impressionist pastel, dreamy softness"),
            StyleItem(id: "concept-art", name: "概念艺术", prompt: "(concept art:1.4), (matte painting:1.3), environment design, epic scale, cinematic concept, sci-fi or fantasy setting, matte painting quality"),
            StyleItem(id: "acrylic", name: "丙烯画", prompt: "(acrylic painting:1.4), (bold acrylic:1.3), fast-drying opaque paint, bright acrylic colors, flat color areas, modern acrylic technique, gallery canvas, contemporary painting style"),
            StyleItem(id: "gouache", name: "水粉画", prompt: "(gouache painting:1.4), (opaque watercolor:1.3), matte opaque pigment, flat color blocks, illustration style gouache, velvety matte finish, poster color quality, graphic design painting"),
            StyleItem(id: "encaustic", name: "蜡画法", prompt: "(encaustic wax painting:1.4), (hot wax art:1.3), beeswax medium, molten wax texture, ancient egyptian technique, luminous wax layers, textured wax surface, encaustic icon style, rich depth from wax"),
            StyleItem(id: "tempera", name: "蛋彩画", prompt: "(egg tempera:1.4), (medieval painting:1.3), egg yolk binder, quick drying, crisp details, renaissance panel painting, religious icon style, matte finish, precise linear work, byzantine art influence"),
        ]),
        ("MJ特色风格", [
            StyleItem(id: "mj-expressive", name: "MJ表现力", prompt: "(expressive:1.4), (mj expressive:1.3), highly emotional and dynamic, exaggerated gestures, intense facial expressions, dramatic poses, powerful body language, storytelling through emotion, raw human feeling captured"),
            StyleItem(id: "mj-scenic", name: "MJ风景", prompt: "(scenic:1.4), (breathtaking view:1.3), majestic landscape, awe-inspiring nature, grand vista, sublime natural beauty, epic natural scenery, postcard perfect view, national geographic award winner"),
            StyleItem(id: "mj-charming", name: "MJ迷人", prompt: "(charming:1.4), (adorable:1.3), cute and appealing, endearing qualities, warm and inviting, delightful character, sweet aesthetic, lovable and pleasant, heartwarming charm"),
            StyleItem(id: "mj-raw", name: "MJ原始", prompt: "(raw photo:1.4), (unfiltered:1.3), unprocessed look, no beautification, authentic unedited, straight from camera, documentary truth, candid realism, untouched photograph"),
            StyleItem(id: "mj-anime", name: "MJ动漫Niji", prompt: "(niji:1.4), (anime style:1.3), japanese anime aesthetic, manga illustration, vibrant anime palette, clean anime linework, anime key visual, detailed anime character design, anime screencap quality"),
            StyleItem(id: "mj-whimsical", name: "MJ奇幻", prompt: "(whimsical:1.4), (playful:1.3), imaginative and fanciful, quirky and fun, lighthearted fantasy, storybook illustration, fairy tale wonder, childlike imagination, magical realism, enchanting nonsense"),
            StyleItem(id: "mj-grunge", name: "MJ颓废", prompt: "(grunge:1.4), (dirty aesthetic:1.3), gritty and raw, worn textures, rebellious attitude, 90s grunge style, distressed materials, underground vibe, anti-perfect, authentic decay, urban decay aesthetic"),
            StyleItem(id: "mj-minimal", name: "MJ极简", prompt: "(minimalist:1.4), (minimalism:1.3), less is more, clean simplicity, essential elements only, lots of negative space, restrained palette, modern minimal design, zen simplicity, elegant reduction"),
            StyleItem(id: "mj-psychedelic", name: "MJ迷幻", prompt: "(psychedelic:1.4), (trippy:1.3), hallucinogenic visuals, swirling patterns, rainbow fractals, acid trip aesthetic, 60s psychedelic art, kaleidoscope colors, mind-expanding visuals, vivid distortions, cosmic consciousness"),
            StyleItem(id: "mj-noir", name: "MJ黑色电影", prompt: "(film noir:1.4), (noir:1.3), black and white crime drama, venetian blind shadows, femme fatale, smoke and shadows, 1940s detective aesthetic, dramatic side lighting, mysterious atmosphere, moral ambiguity"),
            StyleItem(id: "mj-steampunk", name: "MJ蒸汽朋克", prompt: "(steampunk:1.4), (victorian sci-fi:1.3), brass and steam, clockwork precision, gear mechanisms, victorian elegance meets future tech, airship aesthetic, inventor workshop, ornate brass fittings, goggle-wearing adventurer"),
            StyleItem(id: "mj-fantasy", name: "MJ奇幻史诗", prompt: "(fantasy:1.4), (epic fantasy:1.3), tolkien-esque world, magic and wonder, mythical creatures, enchanted realm, fantasy novel cover art, heroic fantasy, magical lighting effects, otherworldly beauty"),
            StyleItem(id: "mj-cybernetic", name: "MJ赛博格", prompt: "(cybernetic:1.4), (bio-mechanical:1.3), flesh fused with machine, robotic enhancements, neural interfaces, chrome prosthetics, human-machine hybrid, transhumanist aesthetic, circuitry under skin, technological evolution"),
        ]),
        ("古典大师", [
            StyleItem(id: "da-vinci", name: "达芬奇", prompt: "(leonardo da vinci style:1.4), (renaissance master:1.3), sfumato technique, soft transitions, anatomical perfection, divine proportion, golden ratio composition, renaissance chiaroscuro, meticulous detail, classical beauty, mona lisa smile quality"),
            StyleItem(id: "van-gogh", name: "梵高", prompt: "(vincent van gogh:1.4), (post-impressionist:1.3), thick impasto brushstrokes, swirling sky patterns, starry night aesthetic, bold complementary colors, emotional brushwork, visible paint texture, tortured artist soul, vibrant yellows and blues"),
            StyleItem(id: "monet", name: "莫奈", prompt: "(claude monet:1.4), (impressionism:1.3), light capturing, broken color strokes, water lily pond aesthetic, haystack series, rouen cathedral light studies, plein air painting, atmospheric impressionism, fleeting light moments, pure impressionist color harmony"),
            StyleItem(id: "picasso", name: "毕加索", prompt: "(pablo picasso:1.4), (cubism:1.3), fragmented geometry, multiple viewpoints simultaneously, abstracted forms, analytical cubism, bold shapes, deconstructed reality, revolutionary composition, synthetic cubism colors, geometric fragmentation of form"),
            StyleItem(id: "klimt", name: "克林姆特", prompt: "(gustav klimt:1.4), (art nouveau:1.3), golden phase style, intricate gold leaf patterns, decorative ornamentation, sensual figures, mosaic-like detail, vienna secession, luxurious patterns, the kiss aesthetic, ornamental luxury"),
            StyleItem(id: "munch", name: "蒙克", prompt: "(edvard munch:1.4), (expressionism:1.3), the scream aesthetic, psychological anxiety in art, turbulent swirling lines, emotional intensity, norwegian expressionism, existential dread visualized, agonized figures, raw human emotion on canvas"),
            StyleItem(id: "kahlo", name: "卡洛", prompt: "(frida kahlo:1.4), (mexican folk art:1.3), surrealist self-portrait tradition, unibrow iconic look, floral crown, mexican symbolism, pain and passion, vibrant folk colors, heart exposed, thorn necklace, identity and heritage in art"),
            StyleItem(id: "hokusai", name: "葛饰北斋", prompt: "(katsushika hokusai:1.4), (ukiyoe:1.3), great wave off kanagawa, japanese woodblock print style, mount fuji aesthetic, flat color planes, bold outlines, emerald and indigo waves, traditional japanese composition, edo period art, iconic wave pattern"),
            StyleItem(id: "vermeer", name: "维米尔", prompt: "(johannes vermeer:1.4), (dutch golden age:1.3), girl with a pearl earring lighting, soft window light from left, intimate domestic scenes, luminous skin tones, pointillist color blending, quiet contemplation, northern renaissance realism, pearl earring catchlight"),
            StyleItem(id: "dali", name: "达利", prompt: "(salvador dali:1.4), (surrealist master:1.3), melting pocket watches, elephants on stilts, dreamlike distortion, paranoid-critical method, hyperrealist surrealism, bizarre metamorphosis, unconscious mind visualization, impossible physics made visual"),
            StyleItem(id: "warhol", name: "沃霍尔", prompt: "(andy warhol:1.4), (pop art icon:1.3), marilyn diptych style, factory studio aesthetic, celebrity culture art, repetition and variation, silkscreen print effect, camp aesthetic, mass media imagery, consumer culture commentary, bright flat colors"),
            StyleItem(id: "renoir", name: "雷诺阿", prompt: "(pierre-auguste renoir:1.4), (impressionist figure:1.3), soft rosy skin tones, outdoor figure painting, dappled sunlight on skin, joyful social scenes, feathery brushstrokes, parisian Belle Epoque, sensuous feminine beauty, impressionist warmth and light"),
            StyleItem(id: "michelangelo", name: "米开朗基罗", prompt: "(michelangelo:1.4), (high renaissance:1.3), sistine chapel ceiling style, heroic male nude, muscular anatomy perfection, twisted contrapposto pose, divine grandeur, monumental scale, sculptural painting technique, terribilita power, classical heroic ideal"),
            StyleItem(id: "rembrandt", name: "伦勃朗", prompt: "(rembrandt van rijn:1.4), (dutch baroque:1.3), rembrandt lighting from above, golden-brown palette, heavy impasto in lights, deep shadow backgrounds, self-portrait mastery, biblical drama, intimate humanity, night watch group composition"),
            StyleItem(id: "turner", name: "透纳", prompt: "(j.m.w. turner:1.4), (romantic painter of light:1.3), atmospheric perspective, luminous mist and fog, shipwreck in storm, sun dissolving in vapor, sublime nature forces, radiant light beams through clouds, romantic transcendence, watercolor-oil technique"),
            StyleItem(id: "degas", name: "德加", prompt: "(edgar degas:1.4), (ballet painter:1.3), dancers backstage, unusual cropping angles, pastel over monotype, asymmetric composition, artificial light sources, ballet rehearsal scenes, intimate observational moments, french impressionist figure specialist"),
            StyleItem(id: "seurat", name: "修拉", prompt: "(georges seurat:1.4), (pointillism:1.3), sunday afternoon style, scientific color theory dots, chromoluminarism technique, tiny distinct points of color, optical color mixing, Grande Jatte island scene, neo-impressionist method, calculated dot-by-dot construction"),
            StyleItem(id: "goya", name: "戈雅", prompt: "(francisco goya:1.4), (romantic-dark:1.3), saturn devouring son darkness, black paintings period, grotesque imagery, war disasters depiction, spanish court portraiture, raw psychological intensity, naked human brutality, tenebrism and terror"),
            StyleItem(id: "caravaggio", name: "卡拉瓦乔", prompt: "(caravaggio:1.4), (baroque dramatist:1.3), extreme tenebrism, spotlight from single candle, ordinary people as saints, dirty feet visible, violent action frozen, emotional immediacy, chiaroscuro mastery, counter-reformation religious drama"),
            StyleItem(id: "ukiyo-e", name: "浮世绘", prompt: "(ukiyo-e:1.4), (japanese woodblock:1.3), hiroshige rain bridge style, flat color areas with bold outlines, mountain landscape with富士山, cherry blossom motifs, courtesan and actor portraits, edo period aesthetic, decorative wave patterns, elegant simplification"),
        ]),
        ("光线氛围", [
            StyleItem(id: "dramatic", name: "戏剧性", prompt: "(dramatic lighting:1.4), (chiaroscuro:1.3), high contrast spotlight, rembrandt lighting, single strong light source, deep shadows, theatrical lighting, moody contrast"),
            StyleItem(id: "ethereal", name: "空灵梦幻", prompt: "(ethereal:1.4), (dreamy:1.3), soft ethereal glow, misty atmosphere, otherworldly light, floating particles, heavenly radiance, soft focus edges, fairy tale lighting"),
            StyleItem(id: "vibrant", name: "鲜艳明亮", prompt: "(vibrant colors:1.4), (saturated:1.3), bright vivid cheerful, high saturation pop, colorful explosion, rainbow palette, maximum color impact"),
            StyleItem(id: "melancholic", name: "忧郁沉静", prompt: "(melancholic mood:1.4), (muted colors:1.3), overcast sky, contemplative sadness, desaturated palette, blue-gray tones, rainy day mood, subdued atmosphere"),
            StyleItem(id: "neon", name: "霓虹灯光", prompt: "(neon lighting:1.4), (cyberpunk:1.3), glowing neon signs, dark background with neon, electric blue and pink neon, blade runner lighting, synthwave vibes"),
            StyleItem(id: "golden-hour", name: "黄金时刻", prompt: "(golden hour:1.4), (warm sunlight:1.3), long sunset shadows, golden warm tones, amber hour light, magical hour photography, honey-colored light"),
            StyleItem(id: "moonlight", name: "月光", prompt: "(moonlight:1.4), (night scene:1.3), silver moonlight glow, serene night, deep blue nocturnal tones, moon illuminating scene, lunar glow"),
            StyleItem(id: "backlit", name: "逆光剪影", prompt: "(backlit:1.4), (silhouette:1.3), rim lighting, contre-jour, lens flare from behind, edge light outline, halo effect, dramatic backlighting"),
            StyleItem(id: "god-rays", name: "耶稣光", prompt: "(god rays:1.4), (crepuscular rays:1.3), volumetric light shafts, divine light beams piercing through clouds, holy light streaming, atmospheric light scattering, cathedral light through windows, spiritual illumination, dramatic rays in mist"),
            StyleItem(id: "bioluminescent", name: "生物荧光", prompt: "(bioluminescent:1.4), (glowing life:1.3), living light emission, deep sea creatures glowing, fluorescent plants at night, organic luminescence, neon-blue biological glow, avatar-style nature lighting, magical creature radiance, dark environment with living light sources"),
            StyleItem(id: "studio-light", name: "影棚灯光", prompt: "(studio lighting:1.4), (professional setup:1.3), softbox lighting, beauty dish reflector, three-point lighting system, controlled shadow placement, fashion photography lighting, ring light fill, hair light separation, background light gradient, professional photo studio setup"),
        ]),
        ("色彩风格", [
            StyleItem(id: "monochrome", name: "黑白", prompt: "(monochrome:1.4), (black and white:1.3), grayscale, high contrast B&W, classic noir photography, ansel adams zone system, timeless monochrome"),
            StyleItem(id: "warm-tones", name: "暖色调", prompt: "(warm color palette:1.4), amber and orange tones, golden warmth, fire colors, sunset palette, cozy warm hues, inviting warmth throughout"),
            StyleItem(id: "cool-tones", name: "冷色调", prompt: "(cool color palette:1.4), teal and blue dominance, cold icy tones, arctic coolness, oceanic blues, refreshing cool hues"),
            StyleItem(id: "pastel-colors", name: "柔和粉彩", prompt: "(pastel colors:1.4), soft palette, light gentle hues, baby color tones, cotton candy palette, spring pastel aesthetic"),
            StyleItem(id: "retro-film", name: "复古胶片", prompt: "(vintage film:1.4), analog photography, faded vintage colors, film grain texture, light leaks, expired film look, nostalgic retro feel"),
            StyleItem(id: "high-key", name: "高调明亮", prompt: "(high key lighting:1.4), bright white tones, overexposed aesthetic, airy brightness, minimal shadows, clean bright aesthetic"),
            StyleItem(id: "duotone", name: "双色调", prompt: "(duotone:1.4), (two-tone:1.3), dual color scheme, limited two-color palette, cyan-orange duotone, magenta-yellow split, graphic design two-tone, print production duotone, bold color contrast pair, stylized limited palette"),
            StyleItem(id: "split-tone", name: "分离调色", prompt: "(split toning:1.4), (color grading:1.3), cool shadows warm highlights, teal and orange split, cinematic color grade, tealandorange look, professional color grading, cross-processed aesthetic, contrasting shadow-highlight tinting"),
        ]),
        ("构图视角", [
            StyleItem(id: "bird-eye", name: "鸟瞰", prompt: "(bird's eye view:1.4), (aerial perspective:1.3), top-down view directly above, god's eye view, drone aerial shot, map-like perspective"),
            StyleItem(id: "low-angle", name: "低角度仰视", prompt: "(low angle shot:1.4), (looking up:1.3), imposing perspective from below, worm's eye view, heroic angle, towering subject, monumental perspective"),
            StyleItem(id: "wide-angle", name: "广角", prompt: "(wide angle lens:1.4), expansive panoramic view, deep depth of field, ultra wide perspective, fisheye distortion edges, immersive wide shot"),
            StyleItem(id: "tilt-shift", name: "移轴微缩", prompt: "(tilt-shift:1.4), (miniature effect:1.3), selective blur, toy town effect, fake miniature, diorama look, toy-like scale illusion"),
            StyleItem(id: "symmetrical", name: "对称构图", prompt: "(symmetrical composition:1.4), perfectly balanced, centered mirror effect, formal symmetry, bilateral balance, harmonious symmetry"),
            StyleItem(id: "dutch-angle", name: "倾斜构图", prompt: "(dutch angle:1.4), tilted frame, dynamic diagonal composition, canted angle, tilted horizon, dynamic asymmetry"),
            StyleItem(id: "rule-of-thirds", name: "三分法", prompt: "(rule of thirds:1.4), (thirds composition:1.3), subject at intersection point, balanced asymmetry, classic photographic composition, grid alignment, visually pleasing off-center placement, professional framing guideline"),
            StyleItem(id: "golden-ratio", name: "黄金分割", prompt: "(golden ratio:1.4), (phi composition:1.3), fibonacci spiral placement, divine proportion, aesthetically perfect positioning, mathematical beauty in composition, naturally pleasing arrangement, 1.618 ratio harmony"),
            StyleItem(id: "frame-within-frame", name: "框中框", prompt: "(frame within frame:1.4), (layered framing:1.3), doorway or window as frame, natural frame within image, picture within picture, architectural framing device, nested composition, looking through opening to subject beyond"),
            StyleItem(id: "leading-lines", name: "引导线", prompt: "(leading lines:1.4), (lines to subject:1.3), converging lines toward focal point, road or path leading into image, railroad tracks perspective, architectural lines directing eye, natural lines guiding viewer gaze to main subject"),
        ]),
    ]

    static func promptForStyles(_ ids: Set<String>, categories: [(String, [StyleItem])]) -> String {
        var prompts: [String] = []
        var styleSummary: [String] = []
        for (_, styles) in categories {
            for style in styles {
                if ids.contains(style.id) {
                    prompts.append(style.prompt)
                    styleSummary.append(style.name)
                }
            }
        }
        let fullStylePrompt = prompts.joined(separator: ", ")
        let summaryTag = styleSummary.isEmpty ? "" : ", (\(styleSummary.joined(separator: "+")):1.2)"
        return fullStylePrompt + summaryTag
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("风格选择")
                    .font(.headline)
                Spacer()
                if !selectedStyles.isEmpty {
                    Button("清除") {
                        selectedStyles.removeAll()
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(styleCategories, id: \.0) { category, styles in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(category)
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)

                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 3),
                                    GridItem(.flexible(), spacing: 3),
                                    GridItem(.flexible(), spacing: 3)
                                ],
                                spacing: 3
                            ) {
                                ForEach(styles) { style in
                                    styleRowCompact(style)
                                }
                            }
                        }
                    }
                }
                .padding(12)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func styleRowCompact(_ style: StyleItem) -> some View {
        let isSelected = selectedStyles.contains(style.id)
        return Button {
            if isSelected {
                selectedStyles.remove(style.id)
            } else {
                selectedStyles.insert(style.id)
            }
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(isSelected ? Color.accentColor : Color.clear)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().stroke(isSelected ? Color.accentColor : Color.gray.opacity(0.35), lineWidth: 1))

                Text(style.name)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .foregroundColor(isSelected ? .primary : .secondary)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .help(style.name)
    }

    private func styleRow(_ style: StyleItem) -> some View {
        Button {
            if selectedStyles.contains(style.id) {
                selectedStyles.remove(style.id)
            } else {
                selectedStyles.insert(style.id)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selectedStyles.contains(style.id) ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundColor(selectedStyles.contains(style.id) ? Color.accentColor : Color.gray.opacity(0.5))

                Text(style.name)
                    .font(.caption)
                    .foregroundColor(.primary)

                Spacer()
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(selectedStyles.contains(style.id) ? Color.accentColor.opacity(0.1) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}

struct StyleItem: Identifiable {
    let id: String
    let name: String
    let prompt: String
}

struct SettingsView: View {
    let generationVM: GenerationViewModel

    var body: some View {
        TabView {
            ComfyUISettingsView(bridge: generationVM.comfyUIBridge)
                .tabItem {
                    Label("ComfyUI", systemImage: "server.rack")
                }
            
            DiagnosticView(comfyUIBridge: generationVM.comfyUIBridge)
                .tabItem {
                    Label("诊断", systemImage: "stethoscope")
                }
        }
        .frame(minWidth: 600, minHeight: 500)
    }
}

struct ComfyUISettingsView: View {
    @ObservedObject var bridge: ComfyUIBridge
    @State private var isChecking = false

    var body: some View {
        Form {
            Section("服务器设置") {
                LabeledContent("端口") {
                    TextField("", value: $bridge.serverPort, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                }

                LabeledContent("状态") {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(bridge.isServerRunning ? .green : .red)
                            .frame(width: 8, height: 8)
                        Text(bridge.isServerRunning ? "运行中" : "未运行")
                            .font(.caption)
                    }
                }

                HStack {
                    Button("检查状态") {
                        isChecking = true
                        Task {
                            _ = await bridge.checkServerStatus()
                            isChecking = false
                        }
                    }
                    .disabled(isChecking)

                    Button("启动服务器") {
                        Task {
                            do {
                                try await bridge.startServer()
                            } catch {
                                print("Failed to start: \(error)")
                            }
                        }
                    }
                    .disabled(bridge.isServerRunning)

                    Button("停止服务器") {
                        bridge.stopServer()
                    }
                    .disabled(!bridge.isServerRunning)
                }
            }

            Section("路径信息") {
                LabeledContent("ComfyUI") {
                    Text(PathManager.shared.comfyUIPath)
                        .font(.caption)
                        .textSelection(.enabled)
                        .lineLimit(1)
                }
                LabeledContent("Python") {
                    Text(PathManager.shared.pythonExecutablePath)
                        .font(.caption)
                        .textSelection(.enabled)
                        .lineLimit(1)
                }
                LabeledContent("用户目录") {
                    Text(PathManager.shared.userDataPath)
                        .font(.caption)
                        .textSelection(.enabled)
                        .lineLimit(1)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
