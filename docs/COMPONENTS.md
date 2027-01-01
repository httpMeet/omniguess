# Component reference

Open [the component library](http://localhost:3000/dev/components) with `npm run dev`. Choose a palette in the header or return to Auto. Theme selection uses the application preference. All other examples use local mock state. Production requests return a missing page.

The examples below use named imports. Import Lucide icons from `lucide-react`. Shared components support server rendering with serializable props. Use a Client Component for event handlers, controlled values or interactive render slots. Pass an icon element to icon slots on buttons and a Lucide component type to the other icon props. Keep component references inside the same rendering boundary.

## GameButton

Import from `@/components/shared/game-button`. Use for text actions. Supports Button props, className, leadingIcon, trailingIcon, fullWidth, disabled and loading. Variants are primary, secondary, outline, ghost and destructive. Sizes are sm, md and lg. Defaults to a medium primary button with type button.

```tsx
<GameButton loading={saving} leadingIcon={<Check aria-hidden />} onClick={save}>
  Save changes
</GameButton>
```

Server-compatible for plain buttons. Use a client owner for pending state. Loading disables activation and exposes a busy state and loading text. Keep visible labels meaningful and announce completion once in the surrounding form.

## IconButton

Import from `@/components/shared/icon-button`. Use for compact, familiar actions. Requires icon and label. Accepts tooltip, active, size, variant, loading, disabled, className and button events. Active represents a toggle and sets aria-pressed. The accessible label remains available without hover.

```tsx
<IconButton
  icon={Bookmark}
  label="Bookmark"
  active={saved}
  onClick={toggle}
  tooltip="Toggle bookmark"
/>
```

Use a client owner for toggles. Static instances can render on the server. Keep essential instructions visible outside the tooltip.

## GamePanel

Import from `@/components/shared/game-panel`. Server-compatible content container with header, title, description, children, footer, className and div attributes. Choose default, elevated, outlined, highlighted or hud. Padding accepts none, sm, md or lg.

```tsx
<GamePanel variant="hud" title="Monitor" padding="lg" footer="Local sample">
  <GameProgress label="Signal" value={72} />
</GamePanel>
```

The supplied title renders as h3. Use a custom header for a different heading level. Decorations ignore pointer events. Preserve space around keyboard outlines.

## SelectionCard

Import from `@/components/shared/selection-card`. Use a native pressed button with title, description, icon, image, badge, meta, indicator, contentClassName, selected, locked, disabled and onClick. Supply non-interactive, button-safe content to image, badge, meta and indicator. Use meaningful image alternatives or empty alt text for decoration.

```tsx
<SelectionCard
  title="Survey"
  description="Wide view"
  icon={Compass}
  selected={selected}
  onClick={choose}
/>
```

A client parent owns selection. Native keyboard activation, aria-pressed and the check icon communicate state (or a custom `indicator` when supplied). Locked and disabled choices reject activation. Use a radio group for forms requiring exclusive radio semantics.

## GameInput

Import from `@/components/shared/game-input`. Label is required. Supply icon, action, helper, error, loading, disabled, className and native input props. Use a single compact labeled button as the optional action.

```tsx
<GameInput
  label="Channel"
  value={code}
  onChange={(e) => setCode(e.target.value)}
  helper="Use three letters."
  error={error}
/>
```

Static or uncontrolled fields support server rendering with defaultValue. Controlled fields use a client owner. Generated IDs connect the visible label, helper and alert to the field. Loading replaces the trailing action, leaving typing available. Disabled fields omit the action.

## StatusBadge

Import from `@/components/shared/status-badge`. Server-compatible status with optional variant, text children and className. General variants are default, success, warning, information, destructive and locked. Comparison variants are exact, partial, incorrect, unknown, higher and lower.

```tsx
<StatusBadge variant="success">Connected</StatusBadge>
<StatusBadge variant="higher" />
```

Keep custom labels consistent with the icon and meaning. Use the active theme for general styling and the stable comparison tokens for feedback. A badge alone does not announce live changes.

## GameProgress

Import from `@/components/shared/game-progress`. Server-compatible determinate progress with value, max (100), label, showPercentage (true), segmented (false) and className.

```tsx
<GameProgress value={3} max={5} label="Review" segmented />
```

Provide a specific label when possible. Base UI exposes progressbar semantics. Segments divide the visual track into tenths. Values clamp to the valid range. Non-finite values and invalid maxima display zero. The accessible percentage remains available when the visible number is hidden.

## HintCard

Import from `@/components/shared/hint-card`. Use title and optional icon or disabled. The state determines the remaining props.

```tsx
<HintCard title="Note" state="locked" requirement="Finish the review." />
<HintCard title="Note" state="available" onReveal={requestRelease} />
<HintCard title="Note" state="revealed" text={authorizedText} />
```

Locked and revealed presentations support the server. An available card uses a client handler. Text is prohibited on locked and available props. The server must authorize disclosure before sending any real text, including in serialized props. A disabled button cannot enforce authorization. Keep unlock requirements readable.

## StatCard

Import from `@/components/shared/stat-card`. Server-compatible metric with label, numeric or textual value, optional icon, support, className and trend containing direction (up or down) and text.

```tsx
<StatCard label="Coverage" value="94%" trend={{ direction: 'up', text: '4%' }} />
```

Use short formatted values where possible. A description list relates label and value. Text conveys trend direction alongside the arrow. Long labels and values wrap.

## GameDialog

Import from `@/components/shared/game-dialog`. Use a client owner with open, onOpenChange, optional trigger element, title, description, children and primary action. Primary takes label, onClick, optional loading and disabled. Secondary takes label and optional onClick and closes the dialog.

```tsx
<GameDialog
  open={open}
  onOpenChange={setOpen}
  trigger={<GameButton>Review</GameButton>}
  title="Review sample"
  description="Check this local example."
  primary={{ label: 'Confirm', onClick: () => setOpen(false) }}
  secondary={{ label: 'Cancel' }}
>
  No settings will be saved.
</GameDialog>
```

Use the trigger for reliable focus restoration. The primary callback owns successful dismissal. Base UI handles modal focus, Escape and close controls. The viewport-constrained popup scrolls for long content.

## LoadingIndicator and Skeleton

Import LoadingIndicator from `@/components/shared/loading-indicator` and Skeleton from `@/components/ui/skeleton`. Both support server rendering. Sizes are sm and md. The indicator accepts label, showText, decorative and className. Skeleton accepts div props and dimensions via className.

```tsx
<LoadingIndicator size="sm" showText label="Loading records" />
<Skeleton className="h-4 w-full" />
```

Use one status per loading region. Use decorative for redundant spinners. Skeletons are hidden from assistive technology. Motion respects the system preference.

## SettingSwitch

Import from `@/components/ui/switch`. Client primitive for labeled binary settings. Supply label, optional description, disabled, size (default or sm), defaultChecked or controlled checked and onCheckedChange. The entire label provides a touch area. Description and name have separate associations.

```tsx
<SettingSwitch
  label="Technical labels"
  description="Show field identifiers"
  checked={enabled}
  onCheckedChange={setEnabled}
/>
```

Use a client parent to react to changes. The switch itself does not persist settings.

## Base Nova primitives

Import each named primitive from the indicated module. Prefer the shared patterns above when they cover the interaction.

| Import path              | Purpose, props and example                                                                                                                                                                                      | Rendering and accessibility                                                            |
| ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| @/components/ui/button   | Native actions with Base UI props, variant and size. `<Button type="submit">Submit</Button>`                                                                                                                    | Server-compatible wrapper. Use a client handler for events and name every icon action. |
| @/components/ui/input    | Native input props. `<Input id="code" defaultValue="ABC" />`                                                                                                                                                    | Server-compatible wrapper. Associate a label using htmlFor.                            |
| @/components/ui/badge    | Short tag with variant, render and span props. `<Badge variant="outline">Draft</Badge>`                                                                                                                         | Client primitive. Use descriptive text.                                                |
| @/components/ui/progress | Numeric value, min, max and children. `<Progress value={30} aria-label="Upload" />`                                                                                                                             | Client primitive. Includes track and indicator. Provide ProgressLabel or aria-label.   |
| @/components/ui/dialog   | Controlled or uncontrolled modal. `<Dialog open={open} onOpenChange={setOpen}><DialogContent><DialogTitle>Review</DialogTitle><DialogDescription>Read the sample.</DialogDescription></DialogContent></Dialog>` | Client primitive. Provide an accessible title, close action and focus return target.   |
| @/components/ui/tooltip  | Supplementary text with trigger, side, align and optional TooltipProvider delay. `<Tooltip><TooltipTrigger render={<Button>Save</Button>} /><TooltipContent>Save locally</TooltipContent></Tooltip>`            | Client primitive. Use a focusable trigger with its own name.                           |
| @/components/ui/switch   | Binary control with size, checked, defaultChecked, disabled and onCheckedChange. `<Switch aria-label="Labels" />`                                                                                               | Client primitive. Prefer SettingSwitch for a visible label and description.            |

## Application shell and navigation

- `@/components/layout/app-shell` exports AppShell. The root layout already supplies `<AppShell>{children}</AppShell>`. Keep one main landmark per page and let the shell own the skip target and safe-area spacing.
- `@/components/layout/floating-navbar` exports FloatingNavbar. This client header uses NavigationItems from `@/components/layout/navigation-items` for both layouts. It owns a single `HowToPlayDialog` instance from `@/components/shared/how-to-play-dialog` so desktop and mobile navigation open the modal without nesting dialogs. Pass pathname and optional onNavigate/onHowToPlay callbacks. Future routes stay disabled until configured.
- `@/components/shared/how-to-play-dialog` exports HowToPlayDialog. Controlled modal built on GameDialog explaining getting started, attribute comparison StatusBadges, confirmed progressive hint thresholds (3 and 5 incorrect guesses), game modes, stopwatch behavior and rankings.
- `@/components/shared/theme-selector` exports ThemeSelector. Render `<ThemeSelector />` under ThemeProvider. The Base UI radio menu supports keyboard movement, selection and Escape. The checkmark reflects manual preference or Automatic, including when both resolve to the same palette.
- `@/components/shared/settings-dialog` exports SettingsDialog. The header passes pathname. A single trigger opens visual settings on desktop and the navigation menu on mobile. The menu opens settings in place. Switches apply immediately. Done dismisses the dialog and focus returns to the trigger.
- `@/components/background/ambient-background` exports AmbientBackground. It owns ParticleField from `@/components/background/particle-field`. Both are client components with no required props. The shell provides decorative semantics and pointer isolation. Never put interactive content inside them.

### Page entrance

Use `PageEntrance` from `@/components/layout/page-entrance` around a short section of server-rendered content. It accepts children, className and an optional preset. The default is fadeUp. Other presets are fadeIn, scaleIn, dialog and menu. The client wrapper leaves server content readable before hydration.

```tsx
<PageEntrance preset="fadeUp">
  <h1 className="type-h1">Preview</h1>
</PageEntrance>
```

Read `useVisualPreferences()` from `@/hooks/use-visual-preferences` in interactive components. It returns preferences, update, reset, systemReduced and reduced. Use reduced to gate motion. Call `update('grid', false)` to hide the grid or `reset()` to restore only visual defaults.
