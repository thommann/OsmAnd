---
name: new-bottom-sheet
description: "
  Scaffold a new bottom sheet fragment following OsmAnd's static showInstance() factory
  pattern and themed inflation via ContextThemeWrapper. Use when creating a new settings
  bottom sheet, implementing a new modal dialog, adding a popup panel, or showing a
  confirmation dialog. Trigger phrases: "new bottom sheet", "create bottom sheet dialog",
  "add bottom sheet", "modal bottom sheet". Do NOT use for full-screen fragments (extend
  BaseOsmAndFragment), or for context menu controllers (use MenuController hierarchy).
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/base/MenuBottomSheetDialogFragment.java` — item-list bottom sheets
- `OsmAnd/src/net/osmand/plus/base/BottomSheetDialogFragment.java` — custom layout bottom sheets
- `OsmAnd/src/net/osmand/plus/base/bottomsheetmenu/BaseBottomSheetItem.java` — item builder
- `OsmAnd/src/net/osmand/plus/base/dialog/DialogManager.java` — controller registration pattern
- An existing example: `OsmAnd/src/net/osmand/plus/settings/bottomsheets/BooleanPreferenceBottomSheet.java`

Choose base class:
- `MenuBottomSheetDialogFragment` — bottom sheet with a standardized typed item list; subclasses implement `createMenuItems(Bundle)`
- `BottomSheetDialogFragment` — fully custom layout

## Steps

### 1. Create the fragment class

Create `OsmAnd/src/net/osmand/plus/<package>/MyBottomSheet.java`:

```java
public class MyBottomSheet extends MenuBottomSheetDialogFragment {
    private static final String TAG = "MyBottomSheet";
    // Arguments Bundle keys:
    private static final String KEY_PARAM = "param";

    private String myParam;

    // REQUIRED: Static factory — never instantiate and add manually
    public static void showInstance(@NonNull FragmentManager fm, @NonNull String param) {
        if (fm.findFragmentByTag(TAG) == null) {
            MyBottomSheet fragment = new MyBottomSheet();
            Bundle args = new Bundle();
            args.putString(KEY_PARAM, param);
            fragment.setArguments(args);
            fragment.show(fm, TAG);
        }
    }

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Bundle args = getArguments();
        myParam = args != null ? args.getString(KEY_PARAM) : null;
    }

    @Override
    public void createMenuItems(Bundle savedInstanceState) {
        // Add items via the helper methods:
        items.add(new TitleItem(getString(R.string.my_sheet_title)));

        items.add(new SimpleBottomSheetItem.Builder()
            .setTitleId(R.string.my_item_label, getActivity())
            .setIcon(getContentIcon(R.drawable.ic_action_something))
            .setOnClickListener(v -> {
                // handle click
                dismiss();
            })
            .create());

        // Dismiss button is added automatically by MenuBottomSheetDialogFragment
    }
}
```

### 2. For custom layout (BottomSheetDialogFragment)

```java
public class MyCustomBottomSheet extends BottomSheetDialogFragment {
    private static final String TAG = "MyCustomBottomSheet";

    public static void showInstance(@NonNull FragmentManager fm) {
        if (fm.findFragmentByTag(TAG) == null) {
            new MyCustomBottomSheet().show(fm, TAG);
        }
    }

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater,
            @Nullable ViewGroup container, @Nullable Bundle savedInstanceState) {
        // CRITICAL: use ContextThemeWrapper for correct theming — NOT setStyle()
        // setStyle() overrides window animation flags and breaks enter/exit transitions
        Context themedCtx = new ContextThemeWrapper(
            requireActivity(), nightMode ? R.style.OsmandDarkTheme : R.style.OsmandLightTheme);
        LayoutInflater themedInflater = inflater.cloneInContext(themedCtx);
        return themedInflater.inflate(R.layout.bottom_sheet_my_custom, container, false);
    }
}
```

### 3. Add landscape width handling

For wide layouts, override `onStart()` to set width:
```java
@Override
public void onStart() {
    super.onStart();
    Dialog dialog = getDialog();
    if (dialog != null) {
        boolean isLandscape = AndroidUiHelper.isOrientationLandscape(getActivity());
        if (isLandscape) {
            Window window = dialog.getWindow();
            if (window != null) {
                window.setLayout(getResources().getDimensionPixelSize(
                    R.dimen.landscape_bottom_sheet_dialog_fragment_width),
                    ViewGroup.LayoutParams.WRAP_CONTENT);
            }
        }
    }
}
```

### 4. Wire result callback (if sheet produces a result)

Use a listener interface rather than `onActivityResult` (deprecated):

```java
public interface OnMySheetResultListener {
    void onMySheetResult(String result);
}

// Store weak ref to avoid holding Activity:
private WeakReference<OnMySheetResultListener> listenerRef;

public void setListener(OnMySheetResultListener listener) {
    this.listenerRef = new WeakReference<>(listener);
}
```

## Common Mistakes

1. **Using setStyle() for theming**: `setStyle(STYLE_NORMAL, R.style.MyTheme)` overrides window animation flags, breaking the slide-in/slide-out animation. Always theme via `ContextThemeWrapper` in `onCreateView()`.

2. **Direct instantiation**: `new MyBottomSheet().show(fm, TAG)` — always use the static `showInstance()` factory, which includes the fragment-tag duplicate guard.

3. **updateMenuItems() after onDestroyView()**: If `updateMenuItems()` is called during rotation, `itemsContainer` may be null. Guard: `if (itemsContainer == null) return;`.

4. **ApplicationMode not passed via arguments**: `BaseOsmAndDialogFragment` restores ApplicationMode from `savedState > arguments > current app mode`. If neither is set, the dialog silently adopts the current mode.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: trigger `showInstance()` and verify the sheet appears with correct theme in both day/night mode. Rotate the device and verify it re-appears without exception.
