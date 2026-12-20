# 0258: The arm simulation holds a drawing of the scanned kind of waste

Date: 18 Dec 2026. Status: accepted (owner's yes). Adds to 0246 and 0251.

The simulation drew every item as the same blue block. Now `WastePicture.of` picks one of ten drawings from the name the
scan gave (Indonesian or English): battery, phone, leaf, banana peel, can, glass bottle, plastic bottle, cup, cardboard, paper.
Anything else keeps the block. An example sort shows its own drawing; a replayed sort shows the item of that sort.

It is the kind of waste, not the item's real shape or size: one camera picture does not give that. The physics is unchanged
(a point mass between the fingertips). The drawing covers the start of the weight arrow.

Also fixed: "Gemini recognised 23 and gave its mass: Plastic bottle g" had its two values swapped.
