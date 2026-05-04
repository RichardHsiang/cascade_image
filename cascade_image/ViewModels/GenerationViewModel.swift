import SwiftUI
import Combine
import UniformTypeIdentifiers

final class GenerationViewModel: ObservableObject {
    @Published var state: GenerationState = .idle
    @Published var userPrompt = ""
    @Published var generatedPrompt = ""
    @Published var currentImage: NSImage?
    @Published var generatedImages: [GeneratedImage] = []
    @Published var progress: Double = 0
    @Published var currentNodeName = ""

    @Published var selectedWorkflow: WorkflowType = .sd15 {
        didSet {
            if oldValue != selectedWorkflow {
                print("🔄 Workflow changed from \(oldValue.displayName) to \(selectedWorkflow.displayName)")
                loadCheckpoints(for: selectedWorkflow)
                if !loadUserParameters() {
                    applyDefaultsForWorkflow(selectedWorkflow)
                } else {
                    randomizeSeed()
                }

                Task {
                    print("🧹 Clearing memory after workflow switch...")
                    await comfyUIBridge.freeMemory()
                }
            }
        }
    }
    @Published var showAdvancedSettings = false

    @Published var width: Int = 512
    @Published var height: Int = 512
    @Published var seed: Int = Int.random(in: 0..<999999999)
    @Published var fixSeed: Bool = false
    @Published var steps: Int = 20
    @Published var cfg: Double = 8.0
    @Published var samplerName: String = "dpmpp_2m"
    @Published var scheduler: String = "karras"
    @Published var negativePrompt: String = "text, watermark"

    @Published var useAIProvider: Bool = true
    @Published var selectedModelName: String = ""
    @Published var availableModels: [String] = []
    @Published var selectedStyles: Set<String> = []
    @Published var upscaleFactor: Double = 2.0
    @Published var selectedHistoryImage: GeneratedImage?
    @Published var sourceImageFilename: String?
    @Published var userUploadedImageData: Data?
    @Published var userUploadedImageFilename: String?
    @Published var selectedCheckpointModel: String = ""
    @Published var availableCheckpoints: [String] = []
    @Published var checkpointSizes: [String: Int64] = [:]
    @Published var checkpointLoadStatus: LoadStatus = .notLoaded

    enum LoadStatus {
        case notLoaded
        case loading
        case loaded
        case failed
        case fallback
    }

    let comfyUIBridge = ComfyUIBridge()
    let workflowEngine = WorkflowEngine()
    let aiProviderService = AIProviderService()
    var generateTask: Task<Void, Never>?

    private let workflowDefaultModel: [WorkflowType: String] = [
        .sd15: "majicmixRealistic_v7.safetensors",
        .upscaleFast: "x4-upscaler-ema.safetensors",
        .playground: "playground-v2.5.safetensors",
        .turbo: "photonium_v10.safetensors"
    ]

    let styleCategories: [(String, [StyleItem])] = [
        ("摄影风格", [
            StyleItem(id: "photographic", name: "摄影写实", prompt: "(photorealistic:1.3), (hyperrealistic:1.3), (raw photo:1.2), 8k uhd, dslr, high fidelity, sharp focus, natural lighting, lifelike, detailed skin texture"),
            StyleItem(id: "cinematic", name: "电影感", prompt: "(cinematic:1.4), (movie still:1.3), (film grain:1.2), anamorphic lens flare, dramatic cinematic lighting, 35mm film, color grading, IMAX quality"),
            StyleItem(id: "portrait", name: "人像摄影", prompt: "(portrait photography:1.3), (bokeh:1.3), (shallow DOF:1.2), 85mm lens, professional headshot, soft background blur, catchlights in eyes, sharp eyes"),
            StyleItem(id: "landscape-photo", name: "风景摄影", prompt: "(landscape photography:1.3), (epic scenery:1.2), wide angle, golden hour light, dramatic clouds, national geographic style, breathtaking vista"),
            StyleItem(id: "macro", name: "微距特写", prompt: "(macro photography:1.4), (extreme close-up:1.3), (shallow DOF:1.2), 100mm macro lens, incredible detail, water droplets, texture visible, razor thin focus plane"),
            StyleItem(id: "street-photo", name: "街头摄影", prompt: "(street photography:1.3), (candid:1.2), documentary style, urban environment, natural moment, street life, 35mm documentary, authentic unposed moment"),
            StyleItem(id: "fashion-photo", name: "时尚摄影", prompt: "(fashion photography:1.4), (vogue editorial:1.3), high fashion shoot, studio lighting, vogue aesthetic, fashion magazine cover, glamorous pose, designer clothing"),
            StyleItem(id: "underwater", name: "水下摄影", prompt: "(underwater photography:1.4), (submerged scene:1.3), underwater lighting, caustic light patterns, bubbles, blue-green tones, ocean depths, raytraced water"),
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
            StyleItem(id: "stained-glass", name: "彩色玻璃", prompt: "(stained glass:1.4), (translucent colored glass:1.3), lead outlines, luminous glow through glass, church window aesthetic, vibrant glass colors"),
            StyleItem(id: "mosaic", name: "马赛克拼贴", prompt: "(mosaic art:1.4), small tile fragments, colorful tesserae, decorative mosaic pattern, ancient roman mosaic style, byzantine mosaic art"),
            StyleItem(id: "graffiti", name: "涂鸦艺术", prompt: "(graffiti art:1.4), (street art:1.3), spray paint on brick wall, urban graffiti, bold tags, vibrant spray colors, aerosol paint texture, street mural"),
            StyleItem(id: "pop-art", name: "波普艺术", prompt: "(pop art:1.4), (andy warhol style:1.3), bold primary colors, halftone dots pattern, comic book aesthetic, commercial art style, screen print look"),
            StyleItem(id: "surrealism", name: "超现实主义", prompt: "(surrealism:1.4), (salvador dali:1.3), dreamlike surreal, impossible geometry, melting clocks, bizarre juxtapositions, subconscious imagery"),
            StyleItem(id: "steampunk", name: "蒸汽朋克", prompt: "(steampunk:1.4), (victorian futurism:1.3), brass gears and cogs, steam-powered machinery, victorian era aesthetics, copper pipes, clockwork mechanisms"),
            StyleItem(id: "cyberpunk", name: "赛博朋克", prompt: "(cyberpunk:1.4), (high-tech low-life:1.3), neon-lit dystopia, cybernetic implants, holographic advertisements, rain-slicked streets, chrome and rust"),
            StyleItem(id: "fantasy-art", name: "奇幻艺术", prompt: "(fantasy art:1.4), (epic fantasy:1.3), dnd illustration style, magic glowing effects, mythical creatures, enchanted forest, spell effects, fantasy book cover art"),
            StyleItem(id: "sci-fi-art", name: "科幻艺术", prompt: "(sci-fi art:1.4), (science fiction:1.3), futuristic technology, spaceship interior, alien worlds, holographic displays, advanced machinery, space opera aesthetic"),
        ]),
        ("绘画风格", [
            StyleItem(id: "watercolor", name: "水彩", prompt: "(watercolor painting:1.4), (soft edges:1.3), wet on wet technique, translucent watercolor washes, paper texture showing through, artistic splatters, flowing pigments"),
            StyleItem(id: "oil-painting", name: "油画", prompt: "(oil painting:1.4), (thick impasto:1.3), rich oil colors, canvas texture visible, palette knife strokes, classical oil technique, museum quality painting"),
            StyleItem(id: "pencil", name: "铅笔素描", prompt: "(pencil drawing:1.4), (graphite sketch:1.3), cross-hatching shading, monochrome pencil, detailed graphite work, fine pencil lines, tonal shading, sketchbook page"),
            StyleItem(id: "digital-art", name: "数字艺术", prompt: "(digital artwork:1.4), (artstation trending:1.3), highly detailed digital illustration, concept art quality, smooth digital gradients, polished render"),
            StyleItem(id: "ink-wash", name: "水墨画", prompt: "(chinese ink wash:1.4), (sumi-e:1.3), minimalist ink painting, flowing black ink, zen aesthetics, negative space, calligraphic lines, wabi-sabi beauty"),
            StyleItem(id: "pastel", name: "粉彩画", prompt: "(pastel drawing:1.4), (soft pastel:1.3), chalky pastel texture, gentle blending, soft muted tones, impressionist pastel, dreamy softness"),
            StyleItem(id: "concept-art", name: "概念艺术", prompt: "(concept art:1.4), (matte painting:1.3), environment design, epic scale, cinematic concept, sci-fi or fantasy setting, matte painting quality"),
            StyleItem(id: "acrylic", name: "丙烯画", prompt: "(acrylic painting:1.4), (bold acrylic:1.3), fast-drying opaque paint, bright acrylic colors, flat color areas, modern acrylic technique, gallery canvas"),
            StyleItem(id: "gouache", name: "水粉画", prompt: "(gouache painting:1.4), (opaque watercolor:1.3), matte opaque pigment, flat color blocks, illustration style gouache, velvety matte finish, poster color quality"),
            StyleItem(id: "encaustic", name: "蜡画法", prompt: "(encaustic wax painting:1.4), (hot wax art:1.3), beeswax medium, molten wax texture, ancient egyptian technique, luminous wax layers, textured wax surface"),
            StyleItem(id: "tempera", name: "蛋彩画", prompt: "(egg tempera:1.4), (medieval painting:1.3), egg yolk binder, quick drying, crisp details, renaissance panel painting, religious icon style, matte finish"),
        ]),
        ("MJ特色风格", [
            StyleItem(id: "mj-expressive", name: "MJ表现力", prompt: "(expressive:1.4), (mj expressive:1.3), highly emotional and dynamic, exaggerated gestures, intense facial expressions, dramatic poses, powerful body language"),
            StyleItem(id: "mj-scenic", name: "MJ风景", prompt: "(scenic:1.4), (breathtaking view:1.3), majestic landscape, awe-inspiring nature, grand vista, sublime natural beauty, epic natural scenery, postcard perfect view"),
            StyleItem(id: "mj-charming", name: "MJ迷人", prompt: "(charming:1.4), (adorable:1.3), cute and appealing, endearing qualities, warm and inviting, delightful character, sweet aesthetic, lovable and pleasant"),
            StyleItem(id: "mj-raw", name: "MJ原始", prompt: "(raw photo:1.4), (unfiltered:1.3), unprocessed look, no beautification, authentic unedited, straight from camera, documentary truth, candid realism"),
            StyleItem(id: "mj-anime", name: "MJ动漫Niji", prompt: "(niji:1.4), (anime style:1.3), japanese anime aesthetic, manga illustration, vibrant anime palette, clean anime linework, anime key visual, detailed anime character design"),
            StyleItem(id: "mj-whimsical", name: "MJ奇幻", prompt: "(whimsical:1.4), (playful:1.3), imaginative and fanciful, quirky and fun, lighthearted fantasy, storybook illustration, fairy tale wonder, childlike imagination"),
            StyleItem(id: "mj-grunge", name: "MJ颓废", prompt: "(grunge:1.4), (dirty aesthetic:1.3), gritty and raw, worn textures, rebellious attitude, 90s grunge style, distressed materials, underground vibe, anti-perfect"),
            StyleItem(id: "mj-minimal", name: "MJ极简", prompt: "(minimalist:1.4), (minimalism:1.3), less is more, clean simplicity, essential elements only, lots of negative space, restrained palette, modern minimal design, zen simplicity"),
            StyleItem(id: "mj-psychedelic", name: "MJ迷幻", prompt: "(psychedelic:1.4), (trippy:1.3), hallucinogenic visuals, swirling patterns, rainbow fractals, acid trip aesthetic, 60s psychedelic art, kaleidoscope colors, mind-expanding visuals"),
            StyleItem(id: "mj-noir", name: "MJ黑色电影", prompt: "(film noir:1.4), (noir:1.3), black and white crime drama, venetian blind shadows, femme fatale, smoke and shadows, 1940s detective aesthetic, dramatic side lighting"),
            StyleItem(id: "mj-steampunk", name: "MJ蒸汽朋克", prompt: "(steampunk:1.4), (victorian sci-fi:1.3), brass and steam, clockwork precision, gear mechanisms, victorian elegance meets future tech, airship aesthetic, inventor workshop"),
            StyleItem(id: "mj-fantasy", name: "MJ奇幻史诗", prompt: "(fantasy:1.4), (epic fantasy:1.3), tolkien-esque world, magic and wonder, mythical creatures, enchanted realm, fantasy novel cover art, heroic fantasy, magical lighting effects"),
            StyleItem(id: "mj-cybernetic", name: "MJ赛博格", prompt: "(cybernetic:1.4), (bio-mechanical:1.3), flesh fused with machine, robotic enhancements, neural interfaces, chrome prosthetics, human-machine hybrid, transhumanist aesthetic"),
        ]),
        ("古典大师", [
            StyleItem(id: "da-vinci", name: "达芬奇", prompt: "(leonardo da vinci style:1.4), (renaissance master:1.3), sfumato technique, soft transitions, anatomical perfection, divine proportion, golden ratio composition, renaissance chiaroscuro"),
            StyleItem(id: "van-gogh", name: "梵高", prompt: "(vincent van gogh:1.4), (post-impressionist:1.3), thick impasto brushstrokes, swirling sky patterns, starry night aesthetic, bold complementary colors, emotional brushwork, visible paint texture"),
            StyleItem(id: "monet", name: "莫奈", prompt: "(claude monet:1.4), (impressionism:1.3), light capturing, broken color strokes, water lily pond aesthetic, haystack series, rouen cathedral light studies, plein air painting, atmospheric impressionism"),
            StyleItem(id: "picasso", name: "毕加索", prompt: "(pablo picasso:1.4), (cubism:1.3), fragmented geometry, multiple viewpoints simultaneously, abstracted forms, analytical cubism, bold shapes, deconstructed reality, revolutionary composition"),
            StyleItem(id: "klimt", name: "克林姆特", prompt: "(gustav klimt:1.4), (art nouveau:1.3), golden phase style, intricate gold leaf patterns, decorative ornamentation, sensual figures, mosaic-like detail, vienna secession, luxurious patterns"),
            StyleItem(id: "munch", name: "蒙克", prompt: "(edvard munch:1.4), (expressionism:1.3), the scream aesthetic, psychological anxiety in art, turbulent swirling lines, emotional intensity, norwegian expressionism, agonized figures, raw human emotion"),
            StyleItem(id: "kahlo", name: "卡洛", prompt: "(frida kahlo:1.4), (mexican folk art:1.3), surrealist self-portrait tradition, unibrow iconic look, floral crown, mexican symbolism, pain and passion, vibrant folk colors, heart exposed"),
            StyleItem(id: "hokusai", name: "葛饰北斋", prompt: "(katsushika hokusai:1.4), (ukiyoe:1.3), great wave off kanagawa, japanese woodblock print style, mount fuji aesthetic, flat color planes, bold outlines, emerald and indigo waves"),
            StyleItem(id: "vermeer", name: "维米尔", prompt: "(johannes vermeer:1.4), (dutch golden age:1.3), girl with a pearl earring lighting, soft window light from left, intimate domestic scenes, luminous skin tones, pointillist color blending, quiet contemplation"),
            StyleItem(id: "dali", name: "达利", prompt: "(salvador dali:1.4), (surrealist master:1.3), melting pocket watches, elephants on stilts, dreamlike distortion, paranoid-critical method, hyperrealist surrealism, bizarre metamorphosis"),
            StyleItem(id: "warhol", name: "沃霍尔", prompt: "(andy warhol:1.4), (pop art icon:1.3), marilyn diptych style, factory studio aesthetic, celebrity culture art, repetition and variation, silkscreen print effect, camp aesthetic, mass media imagery"),
            StyleItem(id: "renoir", name: "雷诺阿", prompt: "(pierre-auguste renoir:1.4), (impressionist figure:1.3), soft rosy skin tones, outdoor figure painting, dappled sunlight on skin, joyful social scenes, feathery brushstrokes, parisian Belle Epoque"),
            StyleItem(id: "michelangelo", name: "米开朗基罗", prompt: "(michelangelo:1.4), (high renaissance:1.3), sistine chapel ceiling style, heroic male nude, muscular anatomy perfection, twisted contrapposto pose, divine grandeur, monumental scale, sculptural painting technique"),
            StyleItem(id: "rembrandt", name: "伦勃朗", prompt: "(rembrandt van rijn:1.4), (dutch baroque:1.3), rembrandt lighting from above, golden-brown palette, heavy impasto in lights, deep shadow backgrounds, self-portrait mastery, biblical drama"),
            StyleItem(id: "turner", name: "透纳", prompt: "(j.m.w. turner:1.4), (romantic painter of light:1.3), atmospheric perspective, luminous mist and fog, shipwreck in storm, sun dissolving in vapor, sublime nature forces, radiant light beams through clouds"),
            StyleItem(id: "degas", name: "德加", prompt: "(edgar degas:1.4), (ballet painter:1.3), dancers backstage, unusual cropping angles, pastel over monotype, asymmetric composition, artificial light sources, ballet rehearsal scenes"),
            StyleItem(id: "seurat", name: "修拉", prompt: "(georges seurat:1.4), (pointillism:1.3), sunday afternoon style, scientific color theory dots, chromoluminarism technique, tiny distinct points of color, optical color mixing, Grande Jatte island scene"),
            StyleItem(id: "goya", name: "戈雅", prompt: "(francisco goya:1.4), (romantic-dark:1.3), saturn devouring son darkness, black paintings period, grotesque imagery, war disasters depiction, spanish court portraiture, raw psychological intensity"),
            StyleItem(id: "caravaggio", name: "卡拉瓦乔", prompt: "(caravaggio:1.4), (baroque dramatist:1.3), extreme tenebrism, spotlight from single candle, ordinary people as saints, dirty feet visible, violent action frozen, emotional immediacy, chiaroscuro mastery"),
            StyleItem(id: "ukiyo-e", name: "浮世绘", prompt: "(ukiyo-e:1.4), (japanese woodblock:1.3), hiroshige rain bridge style, flat color areas with bold outlines, mountain landscape with富士山, cherry blossom motifs, edo period aesthetic"),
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
            StyleItem(id: "god-rays", name: "耶稣光", prompt: "(god rays:1.4), (crepuscular rays:1.3), volumetric light shafts, divine light beams piercing through clouds, holy light streaming, atmospheric light scattering, spiritual illumination"),
            StyleItem(id: "bioluminescent", name: "生物荧光", prompt: "(bioluminescent:1.4), (glowing life:1.3), living light emission, deep sea creatures glowing, fluorescent plants at night, organic luminescence, neon-blue biological glow, avatar-style nature lighting"),
            StyleItem(id: "studio-light", name: "影棚灯光", prompt: "(studio lighting:1.4), (professional setup:1.3), softbox lighting, beauty dish reflector, three-point lighting system, controlled shadow placement, fashion photography lighting, ring light fill"),
        ]),
        ("色彩风格", [
            StyleItem(id: "monochrome", name: "黑白", prompt: "(monochrome:1.4), (black and white:1.3), grayscale, high contrast B&W, classic noir photography, ansel adams zone system, timeless monochrome"),
            StyleItem(id: "warm-tones", name: "暖色调", prompt: "(warm color palette:1.4), amber and orange tones, golden warmth, fire colors, sunset palette, cozy warm hues, inviting warmth throughout"),
            StyleItem(id: "cool-tones", name: "冷色调", prompt: "(cool color palette:1.4), teal and blue dominance, cold icy tones, arctic coolness, oceanic blues, refreshing cool hues"),
            StyleItem(id: "pastel-colors", name: "柔和粉彩", prompt: "(pastel colors:1.4), soft palette, light gentle hues, baby color tones, cotton candy palette, spring pastel aesthetic"),
            StyleItem(id: "retro-film", name: "复古胶片", prompt: "(vintage film:1.4), analog photography, faded vintage colors, film grain texture, light leaks, expired film look, nostalgic retro feel"),
            StyleItem(id: "high-key", name: "高调明亮", prompt: "(high key lighting:1.4), bright white tones, overexposed aesthetic, airy brightness, minimal shadows, clean bright aesthetic"),
            StyleItem(id: "duotone", name: "双色调", prompt: "(duotone:1.4), (two-tone:1.3), dual color scheme, limited two-color palette, cyan-orange duotone, magenta-yellow split, graphic design two-tone, bold color contrast pair"),
            StyleItem(id: "split-tone", name: "分离调色", prompt: "(split toning:1.4), (color grading:1.3), cool shadows warm highlights, teal and orange split, cinematic color grade, tealandorange look, professional color grading"),
        ]),
        ("构图视角", [
            StyleItem(id: "bird-eye", name: "鸟瞰", prompt: "(bird's eye view:1.4), (aerial perspective:1.3), top-down view directly above, god's eye view, drone aerial shot, map-like perspective"),
            StyleItem(id: "low-angle", name: "低角度仰视", prompt: "(low angle shot:1.4), (looking up:1.3), imposing perspective from below, worm's eye view, heroic angle, towering subject, monumental perspective"),
            StyleItem(id: "wide-angle", name: "广角", prompt: "(wide angle lens:1.4), expansive panoramic view, deep depth of field, ultra wide perspective, fisheye distortion edges, immersive wide shot"),
            StyleItem(id: "tilt-shift", name: "移轴微缩", prompt: "(tilt-shift:1.4), (miniature effect:1.3), selective blur, toy town effect, fake miniature, diorama look, toy-like scale illusion"),
            StyleItem(id: "symmetrical", name: "对称构图", prompt: "(symmetrical composition:1.4), perfectly balanced, centered mirror effect, formal symmetry, bilateral balance, harmonious symmetry"),
            StyleItem(id: "dutch-angle", name: "倾斜构图", prompt: "(dutch angle:1.4), tilted frame, dynamic diagonal composition, canted angle, tilted horizon, dynamic asymmetry"),
            StyleItem(id: "rule-of-thirds", name: "三分法", prompt: "(rule of thirds:1.4), (thirds composition:1.3), subject at intersection point, balanced asymmetry, classic photographic composition, grid alignment, visually pleasing off-center placement"),
            StyleItem(id: "golden-ratio", name: "黄金分割", prompt: "(golden ratio:1.4), (phi composition:1.3), fibonacci spiral placement, divine proportion, aesthetically perfect positioning, mathematical beauty in composition, 1.618 ratio harmony"),
            StyleItem(id: "frame-within-frame", name: "框中框", prompt: "(frame within frame:1.4), (layered framing:1.3), doorway or window as frame, natural frame within image, picture within picture, architectural framing device, nested composition"),
            StyleItem(id: "leading-lines", name: "引导线", prompt: "(leading lines:1.4), (lines to subject:1.3), converging lines toward focal point, road or path leading into image, railroad tracks perspective, architectural lines directing eye"),
        ]),
    ]

    var isGenerating: Bool {
        state.isProcessing
    }

    func loadModels() async {
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    let config = self.aiProviderService.activeProvider ?? AIProviderConfig.defaultOllama
                    let service = OllamaProvider(config: config)
                    let models = try await service.listModels()
                    await MainActor.run {
                        self.availableModels = models
                        if self.selectedModelName.isEmpty, let first = models.first {
                            self.selectedModelName = first
                        }
                    }
                }
                group.addTask {
                    try await Task.sleep(nanoseconds: 10_000_000_000)
                    throw CancellationError()
                }
                try await group.next()
            }
        } catch {
            await MainActor.run { availableModels = [] }
        }
    }

    func loadCheckpoints(for workflow: WorkflowType? = nil) {
        let target = workflow ?? selectedWorkflow
        let defaultModel = workflowDefaultModel[target] ?? ""
        checkpointLoadStatus = .loading

        Task {
            do {
                guard comfyUIBridge.isServerRunning else {
                    throw NSError(domain: "ServerNotRunning", code: -1)
                }
                let models = try await comfyUIBridge.getModels(folder: "checkpoints")
                if !models.isEmpty {
                    await MainActor.run {
                        self.availableCheckpoints = models.sorted()
                        self.checkpointLoadStatus = .loaded
                        if self.selectedCheckpointModel.isEmpty || !models.contains(self.selectedCheckpointModel) {
                            self.selectedCheckpointModel = models.contains(defaultModel) ? defaultModel : (models.first ?? "")
                        }
                        print("✅ Loaded \(models.count) checkpoints from server API")
                    }
                    return
                }
                throw NSError(domain: "EmptyModels", code: -2)
            } catch {
                await MainActor.run {
                    let diskModels = loadCheckpointsFromDisk()
                    self.availableCheckpoints = diskModels
                    self.checkpointLoadStatus = diskModels.isEmpty ? .failed : .fallback
                    if self.selectedCheckpointModel.isEmpty || !diskModels.contains(self.selectedCheckpointModel) {
                        self.selectedCheckpointModel = diskModels.contains(defaultModel) ? defaultModel : (diskModels.first ?? "")
                    }
                    print("📂 Loaded \(diskModels.count) checkpoints from disk (fallback)")
                }
            }
        }
    }

    private func loadCheckpointsFromDisk() -> [String] {
        let checkpointDir = "\(ModelManager.modelBaseDirectory)/checkpoints"
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: checkpointDir) else {
            return []
        }
        do {
            let files = try fileManager.contentsOfDirectory(atPath: checkpointDir)
            let modelFiles = files
                .filter { $0.hasSuffix(".safetensors") || $0.hasSuffix(".pth") || $0.hasSuffix(".ckpt") }
                .sorted()

            var sizes: [String: Int64] = [:]
            for file in modelFiles {
                let filePath = "\(checkpointDir)/\(file)"
                if let attrs = try? fileManager.attributesOfItem(atPath: filePath),
                   let size = attrs[.size] as? Int64 {
                    sizes[file] = size
                }
            }
            self.checkpointSizes = sizes
            return modelFiles
        } catch {
            print("⚠️ Failed to read checkpoint directory: \(error.localizedDescription)")
            return []
        }
    }

    func formatFileSize(_ bytes: Int64) -> String {
        if bytes >= 1_000_000_000 {
            return String(format: "%.2fG", Double(bytes) / 1_000_000_000)
        } else if bytes >= 1_048_576 {
            return String(format: "%.2fG", Double(bytes) / 1_073_741_824)
        } else {
            return String(format: "%.1fM", Double(bytes) / 1_048_576)
        }
    }

    @MainActor
    func generate() async {
        if selectedWorkflow != .upscaleFast {
            guard !userPrompt.isEmpty else { return }
        } else {
            guard selectedHistoryImage != nil || userUploadedImageData != nil else { return }
        }

        state = .startingServer

        do {
            // Check if server is running, if not start it
            if !comfyUIBridge.isServerRunning {
                if !(await comfyUIBridge.checkServerStatus()) {
                    print("🚀 Starting ComfyUI server...")
                    try await comfyUIBridge.startServer()
                    print("✅ ComfyUI server started successfully")
                }
            } else {
                print("✅ ComfyUI server already running")
            }

            var finalPrompt = ""

            if selectedWorkflow.hasPromptInput {
                try Task.checkCancellation()
                if useAIProvider {
                    state = .generatingPrompt
                    do {
                        var config = aiProviderService.activeProvider ?? AIProviderConfig.defaultOllama
                        if !selectedModelName.isEmpty {
                            config.model = selectedModelName
                        }
                        let service = OllamaProvider(config: config)
                        generatedPrompt = try await service.generatePrompt(from: userPrompt)
                    } catch {
                        print("⚠️ AI Provider failed, using original prompt: \(error.localizedDescription)")
                        generatedPrompt = userPrompt
                    }
                } else {
                    generatedPrompt = userPrompt
                }

                let stylePrompt = StyleSelectorView.promptForStyles(selectedStyles, categories: styleCategories)

                let basePrompt = useAIProvider ? generatedPrompt : userPrompt
                if !stylePrompt.isEmpty {
                    let styleNames = selectedStyles.compactMap { id in
                        styleCategories.flatMap(\.1).first { $0.id == id }?.name
                    }.joined(separator: "+")
                    finalPrompt = "\(stylePrompt), \(basePrompt), (\(styleNames):1.2)"
                } else {
                    finalPrompt = basePrompt
                }
            }

            try Task.checkCancellation()
            state = .submittingWorkflow

            var uploadedFilename: String?
            if selectedWorkflow == .upscaleFast {
                // Prioritize user uploaded image over history image
                if let userImageData = userUploadedImageData {
                    print("📤 Uploading user image...")
                    uploadedFilename = try await comfyUIBridge.uploadImage(
                        imageData: userImageData,
                        filename: userUploadedImageFilename ?? "upscale_source_\(Int(Date().timeIntervalSince1970)).png"
                    )
                    print("✅ Image uploaded: \(uploadedFilename ?? "unknown")")
                } else if let historyImage = selectedHistoryImage {
                    print("📤 Uploading history image...")
                    uploadedFilename = try await comfyUIBridge.uploadImage(
                        imageData: historyImage.imageData,
                        filename: "upscale_source_\(Int(Date().timeIntervalSince1970)).png"
                    )
                    print("✅ Image uploaded: \(uploadedFilename ?? "unknown")")
                }
            }

            print("🔧 Building workflow for \(selectedWorkflow.displayName)...")
            let workflow = workflowEngine.buildWorkflow(
                workflowType: selectedWorkflow,
                prompt: finalPrompt,
                negativePrompt: negativePrompt,
                width: width,
                height: height,
                seed: seed,
                steps: steps,
                cfg: cfg,
                samplerName: samplerName,
                scheduler: scheduler,
                upscaleFactor: upscaleFactor,
                sourceImageFilename: uploadedFilename ?? sourceImageFilename ?? "",
                inputImagePath: uploadedFilename,
                customCheckpoint: selectedCheckpointModel.isEmpty ? nil : selectedCheckpointModel
            )
            
            print("📋 Workflow built with \(workflow.count) nodes")

            print("🔌 Connecting WebSocket...")
            state = .executing(progress: 0, currentNode: "")
            comfyUIBridge.connectWebSocket(
                onProgress: { [weak self] prog, node in
                    guard let self else { return }
                    DispatchQueue.main.async {
                        if case .executing = self.state {
                            self.state = .executing(progress: prog, currentNode: node)
                        }
                    }
                },
                onComplete: { _ in },
                onError: { [weak self] error in
                    print("❌ WebSocket error: \(error.localizedDescription)")
                    DispatchQueue.main.async {
                        guard let self else { return }
                        
                        if !self.comfyUIBridge.isServerProcessAlive {
                            print("💥 Server process crashed detected via WebSocket")
                            self.comfyUIBridge.markServerStopped()
                            
                            if case .executing = self.state {
                                self.state = .failed("ComfyUI 服务器进程已崩溃")
                            }
                        } else {
                            print("⚠️ WebSocket disconnected but server still alive, attempting reconnect...")
                            Task {
                                try? await Task.sleep(nanoseconds: 1_000_000_000)
                                
                                if self.comfyUIBridge.isServerRunning {
                                    print("🔄 Reconnecting WebSocket...")
                                    self.comfyUIBridge.connectWebSocket(
                                        onProgress: { [weak self] prog, node in
                                            guard let self else { return }
                                            DispatchQueue.main.async {
                                                if case .executing = self.state {
                                                    self.state = .executing(progress: prog, currentNode: node)
                                                }
                                            }
                                        },
                                        onComplete: { _ in },
                                        onError: { reconnectError in
                                            print("❌ Reconnect failed: \(reconnectError.localizedDescription)")
                                        }
                                    )
                                }
                            }
                        }
                    }
                }
            )
            
            // Wait a bit for WebSocket to connect
            try? await Task.sleep(nanoseconds: 500_000_000)

            print("📤 Submitting workflow to server...")
            let promptId = try await comfyUIBridge.submitWorkflow(workflow)
            print("✅ Workflow submitted with ID: \(promptId)")
            await waitForCompletion(promptId: promptId)

        } catch is CancellationError {
            print("⚠️ Generation cancelled by user")
            state = .idle
        } catch {
            print("❌ Generation failed: \(error.localizedDescription)")
            state = .failed(error.localizedDescription)
        }
    }

    @MainActor
    func cancelGeneration() {
        print("🛑 Cancelling generation...")
        generateTask?.cancel()
        comfyUIBridge.disconnectWebSocket()
        Task {
            await comfyUIBridge.interruptExecution()
            // Clear cache and free memory after cancellation
            await comfyUIBridge.freeMemory()
        }
        state = .idle
        print("✅ Generation cancelled and cache cleared")
    }

    func randomizeSeed() {
        if !fixSeed {
            seed = Int.random(in: 0..<999999999)
        }
    }

    func applyDefaultsForWorkflow(_ type: WorkflowType) {
        switch type {
        case .sd15:
            width = 512
            height = 512
            steps = 20
            cfg = 8.0
            samplerName = "dpmpp_2m"
            scheduler = "karras"
            negativePrompt = "text, watermark"
        case .upscaleFast:
            upscaleFactor = 4.0
            steps = 1
            cfg = 0
            samplerName = "euler_ancestral"
            scheduler = "karras"
        case .playground:
            width = 1024
            height = 1024
            steps = 40
            cfg = 2.0
            samplerName = "dpmpp_2m"
            scheduler = "simple"
            negativePrompt = "worst quality, low quality"
        case .turbo:
            width = 512
            height = 512
            steps = 10
            cfg = 6.0
            samplerName = "euler_ancestral"
            scheduler = "normal"
            negativePrompt = "text, watermark"
        }
        clearSavedParameters(for: type)
        randomizeSeed()
    }

    private func paramsKey(for type: WorkflowType) -> String {
        "saved_params_\(type.rawValue)"
    }

    func saveUserParameters() {
        let key = paramsKey(for: selectedWorkflow)
        let params: [String: Any] = [
            "width": width,
            "height": height,
            "steps": steps,
            "cfg": cfg,
            "samplerName": samplerName,
            "scheduler": scheduler,
            "negativePrompt": negativePrompt,
            "upscaleFactor": upscaleFactor,
            "seed": seed,
            "selectedCheckpointModel": selectedCheckpointModel
        ]
        UserDefaults.standard.set(params, forKey: key)
        print("💾 Parameters saved for \(selectedWorkflow.displayName)")
    }

    func loadUserParameters() -> Bool {
        let key = paramsKey(for: selectedWorkflow)
        guard let params = UserDefaults.standard.dictionary(forKey: key) else {
            return false
        }
        if let w = params["width"] as? Int { width = w }
        if let h = params["height"] as? Int { height = h }
        if let s = params["steps"] as? Int { steps = s }
        if let c = params["cfg"] as? Double { cfg = c }
        if let sn = params["samplerName"] as? String { samplerName = sn }
        if let sc = params["scheduler"] as? String { scheduler = sc }
        if let np = params["negativePrompt"] as? String { negativePrompt = np }
        if let uf = params["upscaleFactor"] as? Double { upscaleFactor = uf }
        if let sd = params["seed"] as? Int { seed = sd }
        if let cm = params["selectedCheckpointModel"] as? String { selectedCheckpointModel = cm }
        print("📂 Parameters loaded for \(selectedWorkflow.displayName)")
        return true
    }

    func clearSavedParameters(for type: WorkflowType? = nil) {
        let targetType = type ?? selectedWorkflow
        UserDefaults.standard.removeObject(forKey: paramsKey(for: targetType))
        print("🗑️ Saved parameters cleared for \(targetType.displayName)")
    }

    @MainActor
    private func waitForCompletion(promptId: String) async {
        await waitForCompletionInternal(promptId: promptId, totalRetries: 0)
    }
    
    @MainActor
    private func waitForCompletionInternal(promptId: String, totalRetries: Int) async {
        let maxWait: TimeInterval = 600
        let startTime = Date()
        let pollInterval: TimeInterval = 2.0
        var consecutiveErrors = 0
        let maxTotalRetries = 2

        print("⏳ Waiting for completion of prompt: \(promptId)")

        while Date().timeIntervalSince(startTime) < maxWait {
            if Task.isCancelled {
                print("⚠️ Task cancelled by user")
                state = .idle
                return
            }

            if !comfyUIBridge.isServerProcessAlive {
                print("❌ Server process is no longer alive")
                comfyUIBridge.markServerStopped()
                
                if totalRetries < maxTotalRetries {
                    let newRetries = totalRetries + 1
                    print("🔄 Attempting to restart server (total attempt \(newRetries)/\(maxTotalRetries))...")
                    
                    do {
                        state = .startingServer
                        let restartSuccess = try await comfyUIBridge.restartServer()
                        
                        if restartSuccess {
                            print("✅ Server restarted successfully")
                            
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            
                            comfyUIBridge.resetRestartCounter()
                            
                            state = .executing(progress: 0, currentNode: "重新连接...")
                            comfyUIBridge.connectWebSocket(
                                onProgress: { [weak self] prog, node in
                                    DispatchQueue.main.async {
                                        guard let self, case .executing = self.state else { return }
                                        self.state = .executing(progress: prog, currentNode: node)
                                    }
                                },
                                onComplete: { _ in },
                                onError: { error in
                                    print("❌ WebSocket error after restart: \(error.localizedDescription)")
                                }
                            )
                            
                            try? await Task.sleep(nanoseconds: 1_000_000_000)
                            
                            print("🔄 Resubmitting workflow...")
                            let resubmitStylePrompt = StyleSelectorView.promptForStyles(selectedStyles, categories: styleCategories)
                            let resubmitBasePrompt = generatedPrompt.isEmpty ? userPrompt : generatedPrompt
                            let resubmitStyleNames = selectedStyles.compactMap { id in
                                styleCategories.flatMap(\.1).first { $0.id == id }?.name
                            }.joined(separator: "+")
                            let resubmitFinalPrompt = !resubmitStylePrompt.isEmpty ? "\(resubmitStylePrompt), \(resubmitBasePrompt), (\(resubmitStyleNames):1.2)" : resubmitBasePrompt
                            let workflow = workflowEngine.buildWorkflow(
                                workflowType: selectedWorkflow,
                                prompt: resubmitFinalPrompt,
                                negativePrompt: negativePrompt,
                                width: width,
                                height: height,
                                seed: seed,
                                steps: steps,
                                cfg: cfg,
                                samplerName: samplerName,
                                scheduler: scheduler,
                                upscaleFactor: upscaleFactor,
                                sourceImageFilename: sourceImageFilename ?? "",
                                inputImagePath: sourceImageFilename ?? userUploadedImageFilename,
                                customCheckpoint: selectedCheckpointModel.isEmpty ? nil : selectedCheckpointModel
                            )
                            let newPromptId = try await comfyUIBridge.submitWorkflow(workflow)
                            print("✅ Workflow resubmitted with ID: \(newPromptId)")
                            
                            await waitForCompletionInternal(promptId: newPromptId, totalRetries: newRetries)
                            return
                        } else {
                            print("❌ Maximum restart attempts reached")
                            state = .failed("服务器多次崩溃，已达到最大重试次数 (\(maxTotalRetries) 次)\n\n建议：\n1. 降低图像分辨率（当前 \(width)x\(height)）\n2. 减少采样步数（当前 \(steps)）\n3. 关闭其他占用内存的应用\n4. 重启应用程序")
                            return
                        }
                        
                    } catch {
                        print("❌ Failed to restart server: \(error.localizedDescription)")
                        state = .failed("服务器崩溃，重启失败: \(error.localizedDescription)")
                        return
                    }
                } else {
                    let logPath = PathManager.shared.userDataPath + "/logs/crash_logs.log"
                    if let logContent = try? String(contentsOfFile: logPath, encoding: .utf8) {
                        let lastCrashLog = logContent.components(separatedBy: "=== Server Crash Report ===").last?.prefix(1000) ?? ""
                        print("📋 Last crash log:")
                        print(lastCrashLog)
                    }
                    
                    state = .failed("服务器多次崩溃（内存不足）\n\n建议：\n1. 降低图像分辨率（当前 \(width)x\(height)）\n2. 减少采样步数（当前 \(steps)）\n3. 关闭其他占用内存的应用\n4. 重启应用程序以释放内存")
                    return
                }
            }

            do {
                let history = try await comfyUIBridge.getHistory(promptId: promptId)
                consecutiveErrors = 0

                if let outputs = history["outputs"] as? [String: Any] {
                    for (_, nodeOutputValue) in outputs {
                        guard let nodeOutput = nodeOutputValue as? [String: Any] else { continue }
                        if let images = nodeOutput["images"] as? [[String: Any]] {
                            for imageInfo in images {
                                if let filename = imageInfo["filename"] as? String {
                                    let subfolder = imageInfo["subfolder"] as? String
                                    let folderType = imageInfo["type"] as? String ?? "output"

                                    print("📥 Downloading image: \(filename)")
                                    let imageData = try await comfyUIBridge.getImage(
                                        filename: filename,
                                        subfolder: subfolder,
                                        folderType: folderType
                                    )

                                    if let nsImage = NSImage(data: imageData) {
                                        print("✅ Image received successfully, size: \(nsImage.size)")
                                        await MainActor.run {
                                            currentImage = nsImage
                                            let generated = GeneratedImage(
                                                imageData: imageData,
                                                prompt: userPrompt,
                                                workflowType: selectedWorkflow,
                                                createdAt: Date(),
                                                parameters: [:]
                                            )
                                            generatedImages.insert(generated, at: 0)
                                            print("✅ Image added to history, total images: \(generatedImages.count)")
                                        }
                                    } else {
                                        print("❌ Failed to create NSImage from data")
                                    }

                                    state = .completed
                                    randomizeSeed()
                                    
                                    // Clear cache and free memory after successful completion
                                    print("🧹 Clearing cache after successful generation...")
                                    await comfyUIBridge.freeMemory()
                                    
                                    return
                                }
                            }
                        }
                    }
                }

                if let status = history["status"] as? [String: Any],
                   let statusStr = status["status_str"] as? String,
                   statusStr == "error" {
                    let messages = status["messages"] as? [[String: Any]]
                    let errorMsg = messages?.first?.values.first.flatMap { String(describing: $0) } ?? "未知错误"
                    print("❌ Workflow execution error: \(errorMsg)")
                    state = .failed(errorMsg)
                    return
                }

            } catch {
                if error is CancellationError {
                    print("⚠️ Task cancelled")
                    state = .idle
                    return
                }
                
                consecutiveErrors += 1
                print("⚠️ Error checking history (attempt \(consecutiveErrors)/3): \(error.localizedDescription)")
                
                if consecutiveErrors >= 3 {
                    if !comfyUIBridge.isServerProcessAlive {
                        print("❌ Server crashed after multiple errors")
                        comfyUIBridge.markServerStopped()
                        // Will be handled in next iteration
                    }
                    consecutiveErrors = 0
                }
            }

            try? await Task.sleep(nanoseconds: UInt64(pollInterval * 1_000_000_000))
        }

        print("❌ Generation timeout after \(maxWait) seconds")
        state = .failed("生成超时")
    }

    func saveCurrentImage() -> Bool {
        guard let image = currentImage,
              let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return false
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.png]
        panel.nameFieldStringValue = "cascade_\(Int(Date().timeIntervalSince1970)).png"

        guard panel.runModal() == .OK, let url = panel.url else { return false }

        do {
            try pngData.write(to: url)
            return true
        } catch {
            return false
        }
    }
}
