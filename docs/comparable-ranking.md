# Comparable-property ranking

Featured AI Logic for PropertyPulse. A buyer opens a published listing and gets an ordered set of other published listings, plus the price/distance filter the ranking is compared with.

Saved properties and the side-by-side compare view are a separate Week 3 feature. This screen does not implement that shortlist.

## Contract

| | |
|---|---|
| Inputs | The open listing and every other published listing. Compared attributes: price, distance, property type, amenities, bedrooms, bathrooms, living area. Weights, the price-outlier ratio, and the distance window are inputs the user can move. |
| Output | A ranked list with a 0–1 score and a short reason per attribute, an outlier list, and the baseline list. |
| Data | Listing fields the seller entered. The quality number uses a fixed synthetic set in the app, not accounts or private contact details. Bedrooms, bathrooms, living area, and coordinates are optional. |
| Baseline | Keep listings inside a price band (default 20%) and a distance cutoff (default 10 km), then sort by distance. Type, size, and amenities are ignored. If the open listing has no coordinates, the baseline uses price only and says so. |
| Metric | **nDCG@5**. Gold grades from 0 to 3 are fixed on the synthetic set. Gain at each rank is discounted by log2(rank + 1). The score is that total divided by the ideal order of the same grades. |
| Failure | If every other listing is a price outlier, the ranked list is not trusted. The screen tells the user to use the price/distance filter instead. |
| Fallback | Also used when the listing is not published, every weight is zero, fewer than 2 listings survive outlier removal, or the top score is below 0.45. |

On the default weights the fixed set scores **nDCG@5 = 0.98**. The screen shows that number and recomputes it when the weights change. The 0.02 miss is a full match about 8 km away ranking above a nearer home whose size was left blank.

## How a listing is scored

Each attribute is a similarity from 0 to 1. The score is the weighted average of the attributes that are actually present. Weights default to:

| Attribute | Weight | Similarity |
|---|---|---|
| Price | 30 | 1 minus the relative price gap, floored at 0 |
| Distance | 20 | 1 minus kilometers / 25, floored at 0 |
| Property type | 15 | 1 when the type matches, otherwise 0 |
| Amenities | 15 | Jaccard overlap. Both sides empty counts as missing, not as a match |
| Bedrooms | 8 | 1 minus the absolute difference / 4 |
| Bathrooms | 5 | 1 minus the absolute difference / 3 |
| Living area | 7 | 1 minus the relative area gap |

Missing attributes are dropped and the remaining weights are renormalized. A missing bedroom does not lower the score. The row says which attributes were left out, and confidence is the average share of weight the top results could actually use.

Outliers are removed before ranking:

- Price is an outlier when it is more than 2× the subject in either direction. Exactly 2× stays in.
- Distance is an outlier past 25 km. Exactly 25 km stays in.

Those cutoffs are sliders. Raising the price ratio is the live check that the failure case stops falling back.

## Rejected alternatives

- **Ask a chatbot to rank the listings.** The course requires an explainable result, a named metric, and inputs the owner can change live. A prompt call does not provide that.
- **Sort by price or distance only.** That is the baseline. It cannot tell a nearby house from a condo that matches type, size, and amenities.
- **Train a model.** There is no user-feedback history, and the undergraduate track does not require a valuation model.

Ranking runs on the device over published listings the signed-in user can already read. There is no extra Cloud Function and no external API. The limitation is that the whole published set is read, then filtered on the phone.

## Commits

1. This plan.
2. Optional bedrooms, bathrooms, living area, and coordinates on listings, including validation, the form, and Firestore rules.
3. The ranker, the baseline filter, missing-attribute handling, and the fallback.
4. The fixed synthetic set and nDCG@5.
5. The listing-detail entry and the comparison screen, with the weight and cutoff controls.
6. Unit and widget tests: normal order, invalid and boundary inputs, the fallback, and a failed load.
7. README, the measured metric, and the AI usage entry.

## Tests that have to keep passing

- A complete match ranks above a nearby house of a different type, while the baseline puts that house first.
- A blank attribute is omitted from the score and named on the row.
- Exactly 2× price and exactly the distance cutoff stay in. One step past either is an outlier.
- Drafts are not ranked. All weights at zero, too few survivors, and a top score under 0.45 fall back.
- The all-price-outlier scenario falls back, and nDCG@5 on the fixed set is below 1 because a far exact match outranks a nearer home with no size.
- The detail screen opens the comparison. Zeroing the weights shows the fallback. A failed listing load shows an error.
