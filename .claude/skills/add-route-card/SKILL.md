---
name: add-route-card
description: "
  Scaffold a new MapBaseCard subclass in the route preparation menu: create the class,
  layout XML, and register it in MapRouteInfoMenu.updateCards() in the correct conditional
  block. Use when adding a new section to the route info panel, creating a new route detail
  display, or implementing a new route preparation UI element. Trigger phrases: "add route
  card", "new route panel card", "route info card", "route preparation card". Do NOT use
  for track details cards (TrackMenuFragment uses its own card infrastructure), or for
  individual routing parameter options (use add-routing-parameter for that).
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/routepreparationmenu/cards/BaseCard.java` — base, showDivider/shadow flags
- `OsmAnd/src/net/osmand/plus/routepreparationmenu/cards/MapBaseCard.java` — extends BaseCard with map context
- `OsmAnd/src/net/osmand/plus/routepreparationmenu/MapRouteInfoMenu.java` — `updateCards()` method (~150 lines)
- `OsmAnd/src/net/osmand/plus/routepreparationmenu/cards/WarningCard.java` — minimal real example
- `OsmAnd/src/net/osmand/plus/routepreparationmenu/cards/PublicTransportCard.java` — complex real example

## Steps

### 1. Create the card class

Create `OsmAnd/src/net/osmand/plus/routepreparationmenu/cards/MyFeatureCard.java`:

```java
public class MyFeatureCard extends MapBaseCard {
    private MyData data;

    public MyFeatureCard(@NonNull MapActivity mapActivity, @NonNull MyData data) {
        super(mapActivity);
        this.data = data;
    }

    @Override
    public int getCardLayoutId() {
        return R.layout.card_my_feature; // matches res/layout/card_my_feature.xml
    }

    @Override
    protected void updateContent() {
        // nightMode is available as a field — do NOT query OsmandSettings here
        TextView titleView = view.findViewById(R.id.title);
        titleView.setText(data.getTitle());

        // Button callbacks use CardListener:
        view.findViewById(R.id.action_button).setOnClickListener(v -> {
            if (cardListener != null) {
                cardListener.onCardButtonPressed(this, BUTTON_DETAILS_INDEX);
            }
        });
    }
}
```

**Button index constants** — define as `public static final int BUTTON_*_INDEX = N;` for each button. `onCardButtonPressed(card, index)` uses these indices in `MapRouteInfoMenu`.

### 2. Create the layout XML

Create `OsmAnd/res/layout/card_my_feature.xml`. Model it on `card_warning.xml` for simple cards or `card_public_transport.xml` for cards with buttons. Key pattern:

```xml
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent"
    android:layout_height="wrap_content"
    android:orientation="vertical">
    <!-- content here -->
</LinearLayout>
```

### 3. Register in MapRouteInfoMenu.updateCards()

Open `OsmAnd/src/net/osmand/plus/routepreparationmenu/MapRouteInfoMenu.java`, find `updateCards()`. Add your card in the **correct conditional block** for your route type (normal route, public transport, GPX, etc.):

```java
// Inside the appropriate route-type block:
if (shouldShowMyFeature()) {
    MyFeatureCard myCard = new MyFeatureCard(mapActivity, getMyData());
    myCard.setShowTopShadow(false);
    myCard.setShowBottomShadow(true);
    myCard.setShowDivider(true);
    cards.add(myCard);
}
```

**Important**: `showDivider / showTopShadow / showBottomShadow` are silently ignored if set after `build()` is called. Set them before the card is rendered.

### 4. Handle button callbacks

In `MapRouteInfoMenu.onCardButtonPressed(BaseCard card, int buttonIndex)`, add:

```java
} else if (card instanceof MyFeatureCard) {
    if (buttonIndex == MyFeatureCard.BUTTON_DETAILS_INDEX) {
        // handle details
    }
}
```

### 5. Preserve card state across route updates

`updateCards()` recreates the entire card list on every route update. Use `applyCardsState(cards)` after building the list to restore scroll position and visibility. `applyCardsState` matches by **Class type only** — two cards of the same class cross-contaminate state, so avoid adding two instances of the same card class.

## Common Mistakes

1. **applyCardsState class collision**: If two `WarningCard` instances are in the list, they share state — the second gets the first's scroll position. Use unique subclasses when adding multiple cards of the same general type.

2. **Night mode baked in**: Night mode is captured at card creation time in `BaseCard`. Theme changes won't auto-update rendered cards — `updateCards()` must be called to recreate them.

3. **PublicTransportCard magic button indices**: `DETAILS_BUTTON_INDEX=0`, `SHOW_BUTTON_INDEX=1` are positional. Adding a new button without updating the handler means existing index-based logic calls the wrong handler.

4. **Static fields on MapRouteInfoMenu**: `chooseRoutesVisible`, `waypointsVisible` are static — they persist across route sessions. A card that relies on these for initial state may see stale values from a previous route.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: calculate a route of the type your card targets. Open the route details panel and verify the card appears in the correct position with correct content.
