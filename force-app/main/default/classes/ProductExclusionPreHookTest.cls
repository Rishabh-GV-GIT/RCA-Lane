@IsTest
private class ProductExclusionPreHookTest {

    private static Map<String, Object> itemWithProduct(Id productId) {
        return new Map<String, Object>{
            'tagValue' => new Map<String, Object>{
                'Product' => new Map<String, Object>{ 'tagValue' => (String) productId }
            }
        };
    }

    private static Map<String, Object> itemWithCode(String code) {
        return new Map<String, Object>{
            'tagValue' => new Map<String, Object>{
                'ItemProductCode' => new Map<String, Object>{ 'tagValue' => code }
            }
        };
    }

    private static Id product(String code) {
        Product2 p = new Product2(Name = 'Test ' + code, ProductCode = code, IsActive = true);
        insert p;
        return p.Id;
    }

    private static RevSignaling.TransactionResponse run(List<Object> items) {
        ProductExclusionPreHook.mockItems = items;
        return new ProductExclusionPreHook().execute(null); // TransactionRequest has no public constructor
    }

    @IsTest
    static void failsWhenBothProductsPresent() {
        RevSignaling.TransactionResponse res = run(new List<Object>{
            itemWithProduct(product('TW-022')), itemWithProduct(product('TW-006'))
        });
        Assert.areEqual(RevSignaling.TransactionStatus.FAILED, res.status);
        Assert.isTrue(res.message.contains('TW-022') && res.message.contains('TW-006'), res.message);
    }

    @IsTest
    static void failsWhenCodesComeFromCodeTag() {
        RevSignaling.TransactionResponse res = run(new List<Object>{
            itemWithCode('tw-022'), itemWithCode('TW-006')
        });
        Assert.areEqual(RevSignaling.TransactionStatus.FAILED, res.status);
    }

    @IsTest
    static void passesWithOnlyOneProduct() {
        RevSignaling.TransactionResponse res = run(new List<Object>{
            itemWithProduct(product('TW-022')), itemWithProduct(product('TW-999'))
        });
        Assert.areEqual(RevSignaling.TransactionStatus.SUCCESS, res.status);
    }

    private static Map<String, Object> deletedItemWithCode(String code) {
        return new Map<String, Object>{
            'tagValue' => new Map<String, Object>{
                'ItemProductCode' => new Map<String, Object>{ 'tagValue' => code },
                'ItemUncheckedOnConfig' => new Map<String, Object>{ 'tagValue' => true }
            }
        };
    }

    @IsTest
    static void passesWhenConflictingLineIsBeingDeleted() {
        RevSignaling.TransactionResponse res = run(new List<Object>{
            itemWithCode('TW-022'), deletedItemWithCode('TW-006')
        });
        Assert.areEqual(RevSignaling.TransactionStatus.SUCCESS, res.status, res.message);
    }

    private static Map<String, Object> pricedItemWithCode(String code) {
        return new Map<String, Object>{
            'tagValue' => new Map<String, Object>{
                'ItemProductCode' => new Map<String, Object>{ 'tagValue' => code },
                'NetUnitPrice' => new Map<String, Object>{ 'tagValue' => 100.0 }
            }
        };
    }

    @IsTest
    static void passesOnDeleteWhenAllLinesAlreadyPriced() {
        // Pure delete: hook sees the pre-delete quote, every line priced, nothing new.
        RevSignaling.TransactionResponse res = run(new List<Object>{
            pricedItemWithCode('TW-022'), pricedItemWithCode('TW-006')
        });
        Assert.areEqual(RevSignaling.TransactionStatus.SUCCESS, res.status, res.message);
    }

    @IsTest
    static void failsWhenNewUnpricedLineAddedToConflict() {
        RevSignaling.TransactionResponse res = run(new List<Object>{
            pricedItemWithCode('TW-022'), itemWithCode('TW-006')
        });
        Assert.areEqual(RevSignaling.TransactionStatus.FAILED, res.status);
    }

    @IsTest
    static void passesWithNoItems() {
        RevSignaling.TransactionResponse res = run(new List<Object>{ new Map<String, Object>() });
        Assert.areEqual(RevSignaling.TransactionStatus.SUCCESS, res.status);
    }
}