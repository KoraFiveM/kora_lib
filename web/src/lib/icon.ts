import { createElement, useEffect, useState, type ComponentType } from "react"
import type { LucideProps } from "lucide-react"
import type { IconDefinition, IconName, IconPack, IconPrefix } from "@fortawesome/fontawesome-svg-core"
import type { FontAwesomeIcon as FontAwesomeIconType } from "@fortawesome/react-fontawesome"
import {
    Armchair,
    Camera,
    CircleDot,
    Lightbulb,
    Palette,
    Puzzle,
    Receipt,
    RectangleHorizontal,
    Activity,
    AlertCircle,
    AlertTriangle,
    ArrowLeft,
    ArrowRight,
    Ban,
    Bell,
    Box,
    Briefcase,
    Calendar,
    Car,
    Check,
    CheckCircle,
    ChevronLeft,
    ChevronRight,
    Clock,
    Copy,
    CreditCard,
    Crosshair,
    Database,
    DollarSign,
    Edit,
    FileText,
    Flag,
    List,
    Fuel,
    Gift,
    Hammer,
    Heart,
    Home,
    IdCard,
    Info,
    Key,
    Lock,
    Mail,
    Map,
    MapPin,
    MessageSquare,
    Minus,
    Package,
    Pencil,
    Phone,
    Plus,
    Radio,
    Search,
    Settings,
    Shield,
    ShieldAlert,
    ShoppingBag,
    ShoppingCart,
    Star,
    Trash,
    Trash2,
    Truck,
    Unlock,
    User,
    Users,
    Wallet,
    Wrench,
    X,
    ArrowDownToLine,
    ArrowUp,
    ArrowUpFromLine,
    Banknote,
    Building2,
    Circle,
    CircleOff,
    CircleX,
    ClipboardList,
    Coins,
    Cpu,
    DoorClosed,
    DoorOpen,
    Eraser,
    ExternalLink,
    Fish,
    Flame,
    FlaskConical,
    Footprints,
    HandHeart,
    House,
    Inbox,
    KeyRound,
    Landmark,
    Languages,
    Leaf,
    Link,
    LockKeyhole,
    MapPinned,
    MessageCircle,
    Mic,
    Music2,
    Newspaper,
    PackageCheck,
    PackageOpen,
    PackagePlus,
    PanelsTopLeft,
    Pen,
    Recycle,
    RefreshCw,
    Repeat,
    RotateCcw,
    Route,
    Ruler,
    ScanFace,
    ScanSearch,
    Scissors,
    ShieldCheck,
    Shirt,
    Siren,
    Smile,
    Sparkles,
    Store,
    Syringe,
    Tag,
    Terminal,
    Timer,
    TrendingDown,
    TrendingUp,
    Trophy,
    Unlink,
    UserMinus,
    Warehouse,
    Waves,
    Wind,

} from "lucide-react"

const ICONS: Record<string, ComponentType<LucideProps>> = {
    Armchair,
    Camera,
    CircleDot,
    Lightbulb,
    Palette,
    Puzzle,
    Receipt,
    RectangleHorizontal,
    Activity,
    AlertCircle,
    AlertTriangle,
    ArrowLeft,
    ArrowRight,
    Ban,
    Bell,
    Box,
    Briefcase,
    Calendar,
    Car,
    Check,
    CheckCircle,
    ChevronLeft,
    ChevronRight,
    Clock,
    Copy,
    CreditCard,
    Crosshair,
    Database,
    DollarSign,
    Edit,
    FileText,
    Flag,
    Fuel,
    List,
    Gift,
    Hammer,
    Heart,
    Home,
    IdCard,
    Info,
    Key,
    Lock,
    Mail,
    Map,
    MapPin,
    MessageSquare,
    Minus,
    Package,
    Pencil,
    Phone,
    Plus,
    Radio,
    Search,
    Settings,
    Shield,
    ShieldAlert,
    ShoppingBag,
    ShoppingCart,
    Star,
    Trash,
    Trash2,
    Truck,
    Unlock,
    User,
    Users,
    Wallet,
    Wrench,
    X,
    ArrowDownToLine,
    ArrowUp,
    ArrowUpFromLine,
    Banknote,
    Building2,
    Circle,
    CircleOff,
    CircleX,
    ClipboardList,
    Coins,
    Cpu,
    DoorClosed,
    DoorOpen,
    Eraser,
    ExternalLink,
    Fish,
    Flame,
    FlaskConical,
    Footprints,
    HandHeart,
    House,
    Inbox,
    KeyRound,
    Landmark,
    Languages,
    Leaf,
    Link,
    LockKeyhole,
    MapPinned,
    MessageCircle,
    Mic,
    Music2,
    Newspaper,
    PackageCheck,
    PackageOpen,
    PackagePlus,
    PanelsTopLeft,
    Pen,
    Recycle,
    RefreshCw,
    Repeat,
    RotateCcw,
    Route,
    Ruler,
    ScanFace,
    ScanSearch,
    Scissors,
    ShieldCheck,
    Shirt,
    Siren,
    Smile,
    Sparkles,
    Store,
    Syringe,
    Tag,
    Terminal,
    Timer,
    TrendingDown,
    TrendingUp,
    Trophy,
    Unlink,
    UserMinus,
    Warehouse,
    Waves,
    Wind,
}

const fontAwesomePacks = new globalThis.Map<IconPrefix, Promise<IconPack>>()
const fontAwesomeComponents = new globalThis.Map<string, ComponentType<LucideProps>>()
const imageComponents = new globalThis.Map<string, ComponentType<LucideProps>>()

export function isIconImage(name?: string): boolean {
    if (!name) return false
    if (/^(?:https?:|nui:|https?:\/\/cfx-nui-)/i.test(name)) return true
    return /^(?:\.\/|\/)?[\w@%+.,()[\]{} -]+\.(?:png|webp|gif|jpe?g|svg)(?:\?.*)?$/i.test(name)
}

function imageIcon(src: string): ComponentType<LucideProps> {
    const cached = imageComponents.get(src)
    if (cached) return cached

    const Icon = ({ className, style, "aria-hidden": ariaHidden }: LucideProps) => {
        const [failed, setFailed] = useState(false)
        return failed ? null : createElement("img", {
            src,
            alt: "",
            className,
            style,
            "aria-hidden": ariaHidden,
            onError: () => setFailed(true),
        })
    }
    Icon.displayName = "ImageIcon"
    imageComponents.set(src, Icon)
    return Icon
}

function loadFontAwesomePack(prefix: IconPrefix): Promise<IconPack> {
    const existing = fontAwesomePacks.get(prefix)
    if (existing) return existing

    const pending = prefix === "far"
        ? import("@fortawesome/free-regular-svg-icons").then((module) => module.far)
        : prefix === "fab"
            ? import("@fortawesome/free-brands-svg-icons").then((module) => module.fab)
            : import("@fortawesome/free-solid-svg-icons").then((module) => module.fas)
    fontAwesomePacks.set(prefix, pending)
    void pending.catch(() => fontAwesomePacks.delete(prefix))
    return pending
}

// A pack is keyed by export name (`faUserShield`), not by icon name (`user-shield`), so look
// definitions up by their iconName and aliases. Built once per pack, on first use.
const fontAwesomeNameIndexes = new WeakMap<IconPack, globalThis.Map<string, IconDefinition>>()

function findFontAwesomeIcon(pack: IconPack, iconName: string): IconDefinition | undefined {
    let index = fontAwesomeNameIndexes.get(pack)
    if (!index) {
        index = new globalThis.Map<string, IconDefinition>()
        for (const definition of Object.values(pack)) {
            if (!index.has(definition.iconName)) index.set(definition.iconName, definition)
            for (const alias of definition.icon[2] ?? []) {
                if (typeof alias === "string" && !index.has(alias)) index.set(alias, definition)
            }
        }
        fontAwesomeNameIndexes.set(pack, index)
    }
    return index.get(iconName)
}

function lazyFontAwesomeIcon(prefix: IconPrefix, iconName: IconName): ComponentType<LucideProps> {
    const key = `${prefix}:${iconName}`
    const cached = fontAwesomeComponents.get(key)
    if (cached) return cached

    const Icon = ({ className, style, "aria-hidden": ariaHidden }: LucideProps) => {
        const [definition, setDefinition] = useState<IconDefinition>()
        const [FontAwesomeIcon, setFontAwesomeIcon] = useState<typeof FontAwesomeIconType>()
        const [missing, setMissing] = useState(false)

        useEffect(() => {
            let active = true
            void Promise.all([loadFontAwesomePack(prefix), import("@fortawesome/react-fontawesome")]).then(([pack, module]) => {
                if (!active) return
                const found = findFontAwesomeIcon(pack, iconName)
                if (!found) {
                    warnUnknownIcon(iconName)
                    setMissing(true)
                    return
                }
                setDefinition(found)
                setFontAwesomeIcon(() => module.FontAwesomeIcon)
            }).catch(() => undefined)
            return () => { active = false }
        }, [])

        if (missing) return createElement(Circle, { className, style, "aria-hidden": ariaHidden })
        return definition && FontAwesomeIcon ? createElement(FontAwesomeIcon, {
            icon: definition,
            className,
            style,
            "aria-hidden": ariaHidden,
        }) : null
    }
    Icon.displayName = `LazyFontAwesomeIcon(${key})`
    fontAwesomeComponents.set(key, Icon)
    return Icon
}

function fontAwesomeIcon(name: string): ComponentType<LucideProps> | undefined {
    const separator = name.indexOf(":")
    const explicitPrefix = separator > 0 ? name.slice(0, separator) : undefined
    const iconName = (separator > 0 ? name.slice(separator + 1) : name) as IconName
    if (!iconName) return undefined
    if (explicitPrefix && explicitPrefix !== "fas" && explicitPrefix !== "far" && explicitPrefix !== "fab") return undefined
    return lazyFontAwesomeIcon((explicitPrefix ?? "fas") as IconPrefix, iconName)
}

// Font Awesome's class form, which ox_lib resources pass (`icon = 'fa-solid fa-user-shield'`):
// a style class (`fa-solid`/`fas`, `fa-regular`/`far`, `fa-brands`/`fab`, default solid) and the icon class.
const FONT_AWESOME_STYLES: Record<string, IconPrefix> = {
    "fa-solid": "fas",
    fas: "fas",
    "fa-regular": "far",
    far: "far",
    "fa-brands": "fab",
    fab: "fab",
}

function fontAwesomeClassIcon(name: string): ComponentType<LucideProps> | undefined {
    let prefix: IconPrefix = "fas"
    let iconName: string | undefined
    for (const part of name.trim().split(/\s+/)) {
        if (Object.hasOwn(FONT_AWESOME_STYLES, part)) prefix = FONT_AWESOME_STYLES[part]
        else if (!iconName && part.startsWith("fa-") && part.length > 3) iconName = part.slice(3)
    }
    return iconName ? lazyFontAwesomeIcon(prefix, iconName as IconName) : undefined
}

function toPascalCase(name: string): string {
    return name
        .split(/[-_\s]+/)
        .filter(Boolean)
        .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
        .join("")
}

/**
 * Resolves a MenuItem.icon string to an icon component, accepting either the
 * exact PascalCase name ("ShoppingCart") or a kebab/snake/space-separated
 * variant ("shopping-cart", "shopping_cart"). Returns null for an
 * unrecognized name rather than throwing -- a Lua-side typo shouldn't be able
 * to break menu rendering. Only resolves names in the curated ICONS set above.
 *
 * Own-property lookups only: a bare bracket read on a plain object walks the
 * prototype chain, so names like "__proto__"/"constructor"/"hasOwnProperty"
 * would resolve truthy and get rendered as "components" -- a render-phase
 * crash that unmounts the whole React root.
 */
const ALIASES: Record<string, string> = { door: "DoorClosed" }

const looseIndex = new globalThis.Map<string, string>()
for (const key of Object.keys(ICONS)) looseIndex.set(key.toLowerCase(), key)

function looseIcon(name: string): ComponentType<LucideProps> | undefined {
    const loose = name.toLowerCase().replace(/[-_\s]+/g, "")
    const key = looseIndex.get(loose) ?? looseIndex.get((ALIASES[loose] ?? "").toLowerCase())
    return key ? ICONS[key] : undefined
}

const warnedIcons = new Set<string>()
function warnUnknownIcon(name: string) {
    if (!import.meta.env.DEV || warnedIcons.has(name)) return
    warnedIcons.add(name)
    globalThis.KoraLogger?.warn('lib.nui.icon', `[kora_lib] unknown icon "${name}", rendering fallback`, {  })
}

function ownIcon(key: string): ComponentType<LucideProps> | undefined {
    return Object.hasOwn(ICONS, key) ? ICONS[key] : undefined
}

export function resolveIcon(name?: string): ComponentType<LucideProps> | null {
    if (!name) return null
    if (isIconImage(name)) return imageIcon(name)
    // Before the Lucide lookup: 'fa-solid fa-shield' asks for Font Awesome's shield, not Lucide's.
    const classIcon = fontAwesomeClassIcon(name)
    if (classIcon) return classIcon
    const known = ownIcon(name) ?? ownIcon(toPascalCase(name)) ?? looseIcon(name)
    if (known) return known
    if (/^[A-Z]/.test(name) && !name.includes(":")) {
        warnUnknownIcon(name)
        return Circle
    }
    return fontAwesomeIcon(name) ?? null
}
